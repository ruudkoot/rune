(* libraries: test/unit io random unicode json tensor nn nn/llm *)
(* Black-box acceptance tests for NnTokenizer: Byte-Level BPE, SentencePiece
   BPE, SentencePiece Unigram Viterbi, and WordPiece loaded from both GGUF
   metadata and HuggingFace tokenizer.json; UTF-8/emoji round-trip, <0xXX>
   byte fallback, incremental stream_decoder across split multi-byte UTF-8,
   all 6 chat templates, and maxTokens/maxMerges bomb bounds. *)
structure LlmTokenizerTests =
struct
  structure Tok = NnTokenizer
  structure G = Gguf
  structure E = NnError
  structure L = NnLimits

  val check = Expect.that

  fun isErr (expected : E.error_code) (E.NnError {code, ...}) = code = expected
    | isErr _ _ = false

  fun jInt (n : int) : Json.value =
    Json.Number (if n < 0 then "-" ^ Int.toString (~n) else Int.toString n)

  fun jReal (r : real) : Json.value =
    let val s = Real.toString r
    in Json.Number (String.translate (fn #"~" => "-" | c => String.str c) s) end

  (* Standard GPT-2 256-byte to UTF-8 string bijection *)
  val gpt2ByteSyms : string list =
    let
      fun isDirect b =
        (b >= 33 andalso b <= 126)
        orelse (b >= 161 andalso b <= 172)
        orelse (b >= 174 andalso b <= 255)
      fun loop (b, extra, acc) =
        if b >= 256 then List.rev acc
        else
          let
            val (cp, extra') = if isDirect b then (b, extra) else (256 + extra, extra + 1)
          in
            loop (b + 1, extra', Utf8.encode cp :: acc)
          end
    in
      loop (0, 0, [])
    end

  fun testByteBpeGgufAndHfJson () =
    let
      val sp = List.nth (gpt2ByteSyms, 32) (* Ġ *)
      val extraVocab = [
        sp ^ "w", "o", "r", "l", "d", sp ^ "wo", "rld", sp ^ "world",
        "<|bos|>", "<|eos|>", "<|pad|>"
      ]
      val allTokens = gpt2ByteSyms @ extraVocab
      val merges = [
        sp ^ " w",
        "r l",
        "rl d",
        sp ^ "w o",
        sp ^ "wo rld"
      ]
      val bosIdx = List.length gpt2ByteSyms + 8
      val eosIdx = List.length gpt2ByteSyms + 9
      val padIdx = List.length gpt2ByteSyms + 10
      val tokTypes = List.tabulate (List.length allTokens, fn i =>
        if i = bosIdx orelse i = eosIdx orelse i = padIdx then 3 else 1)

      val bytes = G.encode {
        metadata = [
          ("tokenizer.ggml.model", G.KvString "gpt2"),
          ("tokenizer.ggml.pre", G.KvString "gpt2"),
          ("tokenizer.ggml.tokens", G.KvArray {elemType = G.KvTypeString, items = List.map G.KvString allTokens}),
          ("tokenizer.ggml.merges", G.KvArray {elemType = G.KvTypeString, items = List.map G.KvString merges}),
          ("tokenizer.ggml.token_type", G.KvArray {elemType = G.KvTypeInt32, items = List.map (G.KvInt32 o Int32.fromInt) tokTypes}),
          ("tokenizer.ggml.bos_token_id", G.KvUInt32 (Word32.fromInt bosIdx)),
          ("tokenizer.ggml.eos_token_id", G.KvUInt32 (Word32.fromInt eosIdx)),
          ("tokenizer.ggml.padding_token_id", G.KvUInt32 (Word32.fromInt padIdx)),
          ("tokenizer.ggml.add_bos_token", G.KvBool true),
          ("tokenizer.ggml.add_eos_token", G.KvBool false),
          ("tokenizer.chat_template", G.KvString "chatml-tmpl")
        ],
        tensors = []
      }
      val hdr = G.inspectSource L.defaultLimits (ByteSource.fromBytes bytes)
      val tokGguf = Tok.fromGguf L.defaultLimits hdr

      val vocabPairs = List.tabulate (List.length allTokens, fn i =>
        (List.nth (allTokens, i), jInt i))
      val hfObj = Json.Object [
        ("added_tokens", Json.Array [
          Json.Object [("id", jInt bosIdx), ("content", Json.String "<|bos|>"), ("special", Json.Bool true)],
          Json.Object [("id", jInt eosIdx), ("content", Json.String "<|eos|>"), ("special", Json.Bool true)]
        ]),
        ("pre_tokenizer", Json.Object [("type", Json.String "ByteLevel"), ("add_prefix_space", Json.Bool false)]),
        ("decoder", Json.Object [("type", Json.String "ByteLevel")]),
        ("model", Json.Object [
          ("type", Json.String "BPE"),
          ("vocab", Json.Object vocabPairs),
          ("merges", Json.Array (List.map Json.String merges))
        ])
      ]
      val tokHf = Tok.fromHfJson L.defaultLimits (Json.encode hfObj)

      val sample = "hi world! caf\195\169 \240\159\154\128"
      val idsG = Tok.encode {addBos = true, addEos = true} tokGguf sample
      val decG = Tok.decode {skipSpecial = true} tokGguf idsG
      val decKeep = Tok.decode {skipSpecial = false} tokGguf idsG
      val idsH = Tok.encode {addBos = false, addEos = false} tokHf sample
      val decH = Tok.decode {skipSpecial = true} tokHf idsH
      val worldMergedId = Option.valOf (Tok.tokenToId tokGguf (sp ^ "world"))

      (* Streaming UTF-8 split across 4 bytes of rocket emoji (U+1F680: F0 9F 9A 80) *)
      val sd0 = Tok.newStream {skipSpecial = true} tokGguf
      val (s1, sd1) = Tok.feedToken (sd0, 0xF0)
      val (s2, sd2) = Tok.feedToken (sd1, 0x9F)
      val (s3, sd3) = Tok.feedToken (sd2, 0x9A)
      val (s4, sd4) = Tok.feedToken (sd3, 0x80)
      val (sTrunc, sdTrunc) = Tok.feedToken (sd4, 0xF0)
      val sFlush = Tok.flushStream sdTrunc
    in
      check ("ByteBpe metadata & special tokens",
        Tok.modelKind tokGguf = Tok.ByteBpe
        andalso Tok.vocabSize tokGguf = List.length allTokens
        andalso Tok.bosId tokGguf = SOME bosIdx
        andalso Tok.eosId tokGguf = SOME eosIdx
        andalso Tok.padId tokGguf = SOME padIdx
        andalso Tok.addBosDefault tokGguf
        andalso not (Tok.addEosDefault tokGguf)
        andalso Tok.chatTemplate tokGguf = SOME "chatml-tmpl"
        andalso Tok.isSpecialToken tokGguf bosIdx
        andalso not (Tok.isSpecialToken tokGguf 65));
      check ("ByteBpe GGUF & HF round-trip ASCII/UTF-8/emoji + merges",
        decG = sample
        andalso decH = sample
        andalso hd idsG = bosIdx
        andalso List.last idsG = eosIdx
        andalso List.exists (fn id => id = worldMergedId) idsG
        andalso decKeep = "<|bos|>" ^ sample ^ "<|eos|>");
      check ("ByteBpe incremental stream_decoder across split 4-byte emoji + flushStream",
        s1 = "" andalso s2 = "" andalso s3 = "" andalso s4 = "\240\159\154\128"
        andalso sTrunc = "" andalso sFlush = "\239\191\189")
    end

  fun testSpmBpeUnigramAndWordPiece () =
    let
      (* 1. SentencePiece BPE with metaspace U+2581 and <0xXX> byte fallback *)
      val spmMeta = "\226\150\129"
      val hexSyms = List.tabulate (256, fn b =>
        let
          fun hexDigit n = String.sub ("0123456789ABCDEF", n)
        in
          "<0x" ^ String.str (hexDigit (b div 16)) ^ String.str (hexDigit (b mod 16)) ^ ">"
        end)
      val spmTokens = ["<unk>", "<s>", "</s>", spmMeta, "h", "i", spmMeta ^ "h", spmMeta ^ "hi"] @ hexSyms
      val spmScores = List.tabulate (List.length spmTokens, fn i =>
        if i = 6 then ~1.0 else if i = 7 then ~2.0 else Real.fromInt (~10 - i))
      val spmTypes = [2, 3, 3, 1, 1, 1, 1, 1] @ List.tabulate (256, fn _ => 6)
      val spmBytes = G.encode {
        metadata = [
          ("tokenizer.ggml.model", G.KvString "llama"),
          ("tokenizer.ggml.tokens", G.KvArray {elemType = G.KvTypeString, items = List.map G.KvString spmTokens}),
          ("tokenizer.ggml.scores", G.KvArray {elemType = G.KvTypeFloat32, items = List.map (G.KvFloat32 o Real32.fromLarge IEEEReal.TO_NEAREST) spmScores}),
          ("tokenizer.ggml.token_type", G.KvArray {elemType = G.KvTypeInt32, items = List.map (G.KvInt32 o Int32.fromInt) spmTypes}),
          ("tokenizer.ggml.bos_token_id", G.KvUInt32 (Word32.fromInt 1)),
          ("tokenizer.ggml.eos_token_id", G.KvUInt32 (Word32.fromInt 2)),
          ("tokenizer.ggml.unknown_token_id", G.KvUInt32 (Word32.fromInt 0)),
          ("tokenizer.ggml.add_space_prefix", G.KvBool true)
        ],
        tensors = []
      }
      val tokSpm = Tok.fromGguf L.defaultLimits (G.inspectSource L.defaultLimits (ByteSource.fromBytes spmBytes))
      val spmIds = Tok.encode {addBos = false, addEos = false} tokSpm "hi!"
      val spmDec = Tok.decode {skipSpecial = true} tokSpm spmIds

      (* 2. SentencePiece Unigram Viterbi DP:
            "abc" = "a"(-5) + "bc"(-1) -> -6 vs "ab"(-2) + "c"(-6) -> -8 *)
      val uniHf = Json.Object [
        ("normalizer", Json.Object [("type", Json.String "NFKC")]),
        ("pre_tokenizer", Json.Object [("type", Json.String "Metaspace"), ("replacement", Json.String spmMeta), ("add_prefix_space", Json.Bool false)]),
        ("decoder", Json.Object [("type", Json.String "Metaspace"), ("replacement", Json.String spmMeta), ("add_prefix_space", Json.Bool false)]),
        ("model", Json.Object [
          ("type", Json.String "Unigram"),
          ("unk_id", jInt 0),
          ("vocab", Json.Array [
            Json.Array [Json.String "<unk>", jReal ~100.0],
            Json.Array [Json.String "a", jReal ~5.0],
            Json.Array [Json.String "b", jReal ~5.0],
            Json.Array [Json.String "c", jReal ~6.0],
            Json.Array [Json.String "ab", jReal ~2.0],
            Json.Array [Json.String "bc", jReal ~1.0]
          ])
        ])
      ]
      val tokUni = Tok.fromHfJson L.defaultLimits (Json.encode uniHf)
      val uniIds = Tok.encode {addBos = false, addEos = false} tokUni "abc"

      (* 3. WordPiece with BertNormalizer + ## continuation + [UNK] *)
      val wpHf = Json.Object [
        ("normalizer", Json.Object [
          ("type", Json.String "BertNormalizer"),
          ("clean_text", Json.Bool true),
          ("handle_chinese_chars", Json.Bool true),
          ("strip_accents", Json.Bool true),
          ("lowercase", Json.Bool true)
        ]),
        ("pre_tokenizer", Json.Object [("type", Json.String "BertPreTokenizer")]),
        ("decoder", Json.Object [("type", Json.String "WordPiece"), ("prefix", Json.String "##")]),
        ("model", Json.Object [
          ("type", Json.String "WordPiece"),
          ("unk_token", Json.String "[UNK]"),
          ("continuing_subword_prefix", Json.String "##"),
          ("max_input_chars_per_word", jInt 100),
          ("vocab", Json.Object [
            ("[UNK]", jInt 0),
            ("play", jInt 1),
            ("##ing", jInt 2),
            (",", jInt 3)
          ])
        ])
      ]
      val tokWp = Tok.fromHfJson L.defaultLimits (Json.encode wpHf)
      val wpIds = Tok.encode {addBos = false, addEos = false} tokWp "Playing, zzz"
      val wpDec = Tok.decode {skipSpecial = false} tokWp wpIds
    in
      check ("SpmBpe metaspace + <0xXX> byte fallback round-trip",
        Tok.modelKind tokSpm = Tok.SpmBpe
        andalso spmDec = "hi!"
        andalso List.exists (fn id => id = Option.valOf (Tok.tokenToId tokSpm "<0x21>")) spmIds);
      check ("Unigram Viterbi picks optimal path [a, bc] = [1, 5]",
        Tok.modelKind tokUni = Tok.Unigram
        andalso uniIds = [1, 5]
        andalso Tok.decode {skipSpecial = true} tokUni uniIds = "abc");
      check ("WordPiece BertNormalizer + ## + [UNK]",
        Tok.modelKind tokWp = Tok.WordPiece
        andalso Tok.unkId tokWp = SOME 0
        andalso wpIds = [1, 2, 3, 0]
        andalso wpDec = "playing, [UNK]")
    end

  fun testChatTemplatesAndBombs () =
    let
      val msgs = [
        {role = "system", content = "Be concise."},
        {role = "user", content = "Hello"}
      ]
      val tmpls = [
        (Tok.ChatML, "<|im_start|>user"),
        (Tok.Llama3, "<|start_header_id|>user<|end_header_id|>"),
        (Tok.Llama2, "<<SYS>>"),
        (Tok.Gemma, "<start_of_turn>user"),
        (Tok.Mistral, "[INST]"),
        (Tok.Plain, "user: Hello")
      ]
      fun contains sub s =
        let
          val m = String.size sub
          val n = String.size s
          fun loop i =
            if i + m > n then false
            else if String.substring (s, i, m) = sub then true
            else loop (i + 1)
        in
          loop 0
        end
      val () = List.app (fn (tmpl, needle) =>
        let val rendered = Tok.applyChatTemplate tmpl msgs
        in check ("applyChatTemplate contains " ^ needle, contains needle rendered) end) tmpls

      val smallBytes = G.encode {
        metadata = [
          ("tokenizer.ggml.model", G.KvString "gpt2"),
          ("tokenizer.ggml.tokens", G.KvArray {elemType = G.KvTypeString, items = [G.KvString "a", G.KvString "b", G.KvString "ab"]}),
          ("tokenizer.ggml.merges", G.KvArray {elemType = G.KvTypeString, items = [G.KvString "a b"]})
        ],
        tensors = []
      }
      val smallHdr = G.inspectSource L.defaultLimits (ByteSource.fromBytes smallBytes)
      val limTokens : L.limits = {
        maxProtoDepth = 4, maxMetadataDepth = 8, maxNodes = 10,
        maxTensorBytes = IntInf.fromInt 1000, maxHeaderBytes = 10000,
        maxStringBytes = 1000, maxElements = IntInf.fromInt 1000,
        maxEntries = 100, maxRank = 8, maxArrayLen = 100,
        maxTokens = 2, maxMerges = 10, maxKvSeqLen = 10
      }
      val limMerges : L.limits = {
        maxProtoDepth = 4, maxMetadataDepth = 8, maxNodes = 10,
        maxTensorBytes = IntInf.fromInt 1000, maxHeaderBytes = 10000,
        maxStringBytes = 1000, maxElements = IntInf.fromInt 1000,
        maxEntries = 100, maxRank = 8, maxArrayLen = 100,
        maxTokens = 10, maxMerges = 0, maxKvSeqLen = 10
      }
      val emptyVocabJson = Json.encode (Json.Object [
        ("model", Json.Object [
          ("type", Json.String "BPE"),
          ("vocab", Json.Object []),
          ("merges", Json.Array [])
        ])
      ])
    in
      Expect.raises ("maxTokens bomb raises LimitExceeded", isErr E.LimitExceeded,
        fn () => ignore (Tok.fromGguf limTokens smallHdr));
      Expect.raises ("maxMerges bomb raises LimitExceeded", isErr E.LimitExceeded,
        fn () => ignore (Tok.fromGguf limMerges smallHdr));
      Expect.raises ("fromHfJson empty vocab raises FormatError", isErr E.FormatError,
        fn () => ignore (Tok.fromHfJson L.defaultLimits emptyVocabJson))
    end

  val tests =
    Test.describe "llm/tokenizer"
      [Test.it "byte-bpe-gguf-hf-and-stream" testByteBpeGgufAndHfJson,
       Test.it "spm-bpe-unigram-and-wordpiece" testSpmBpeUnigramAndWordPiece,
       Test.it "chat-templates-and-bombs" testChatTemplatesAndBombs]
end

structure LlmTokenizerTestsMain =
  Main (struct val name = "llm/tokenizer" val tests = LlmTokenizerTests.tests end)
val () = LlmTokenizerTestsMain.main ()
