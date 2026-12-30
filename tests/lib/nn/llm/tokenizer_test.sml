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
        "<|bos|>", "<|eos|>", "<|pad|>", "rl"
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

  fun testB20B21AndStreamRegressions () =
    let
      (* B20: Full Unicode NFKC via Normalize.nfkc (characters outside old 40-entry stub) *)
      val spmMeta = "\226\150\129"
      val nfkcHf = Json.Object [
        ("normalizer", Json.Object [("type", Json.String "NFKC")]),
        ("pre_tokenizer", Json.Object [
          ("type", Json.String "Metaspace"),
          ("replacement", Json.String spmMeta),
          ("add_prefix_space", Json.Bool false)
        ]),
        ("decoder", Json.Object [
          ("type", Json.String "Metaspace"),
          ("replacement", Json.String spmMeta),
          ("add_prefix_space", Json.Bool false)
        ]),
        ("model", Json.Object [
          ("type", Json.String "Unigram"),
          ("unk_id", jInt 0),
          ("vocab", Json.Array [
            Json.Array [Json.String "<unk>", jReal ~100.0],
            Json.Array [Json.String "I", jReal ~1.0],
            Json.Array [Json.String "C", jReal ~1.0],
            Json.Array [Json.String "2", jReal ~1.0],
            Json.Array [Json.String "1", jReal ~1.0],
            Json.Array [Json.String "d", jReal ~1.0],
            Json.Array [Json.String "\197\190", jReal ~1.0] (* U+017E *)
          ])
        ])
      ]
      val tokNfkc = Tok.fromHfJson L.defaultLimits (Json.encode nfkcHf)
      (* U+2160 (Roman I -> I), U+2102 (double-struck C -> C), U+3251 (circled 21 -> 21), U+01C6 (dz with caron -> d + U+017E) *)
      val nfkcInput = "\226\133\160\226\132\130\227\137\145\199\134"
      val nfkcIds = Tok.encode {addBos = false, addEos = false} tokNfkc nfkcInput

      (* GGUF SpmBpe also applies full Normalize.nfkc *)
      val nfkcGgufBytes = G.encode {
        metadata = [
          ("tokenizer.ggml.model", G.KvString "llama"),
          ("tokenizer.ggml.tokens", G.KvArray {
            elemType = G.KvTypeString,
            items = List.map G.KvString ["<unk>", "<s>", "</s>", "I", "C", "2", "1"]
          }),
          ("tokenizer.ggml.scores", G.KvArray {
            elemType = G.KvTypeFloat32,
            items = List.map (G.KvFloat32 o Real32.fromLarge IEEEReal.TO_NEAREST)
                      [~10.0, ~10.0, ~10.0, ~1.0, ~1.0, ~1.0, ~1.0]
          }),
          ("tokenizer.ggml.token_type", G.KvArray {
            elemType = G.KvTypeInt32,
            items = List.map (G.KvInt32 o Int32.fromInt) [2, 3, 3, 1, 1, 1, 1]
          }),
          ("tokenizer.ggml.bos_token_id", G.KvUInt32 0w1),
          ("tokenizer.ggml.eos_token_id", G.KvUInt32 0w2),
          ("tokenizer.ggml.unknown_token_id", G.KvUInt32 0w0),
          ("tokenizer.ggml.add_space_prefix", G.KvBool false)
        ],
        tensors = []
      }
      val tokNfkcGguf = Tok.fromGguf L.defaultLimits (G.inspectSource L.defaultLimits (ByteSource.fromBytes nfkcGgufBytes))
      val nfkcGgufIds = Tok.encode {addBos = false, addEos = false} tokNfkcGguf "\226\133\160\226\132\130\227\137\145"

      (* B21: HF Sequence [Split(Regex), ByteLevel(use_regex=false)] honors Split regex
         instead of hardcoding PreLlama3 (\p{N}{1,3}). With single-digit \p{N}, "123"
         must split into ["1", "2", "3"] rather than merging into "123". *)
      val qwenSplitHf = Json.Object [
        ("pre_tokenizer", Json.Object [
          ("type", Json.String "Sequence"),
          ("pretokenizers", Json.Array [
            Json.Object [
              ("type", Json.String "Split"),
              ("pattern", Json.Object [("Regex", Json.String "\\p{L}+|\\p{N}| ?[^\\s\\p{L}\\p{N}]+|\\s+")]),
              ("behavior", Json.String "Isolated"),
              ("invert", Json.Bool false)
            ],
            Json.Object [
              ("type", Json.String "ByteLevel"),
              ("add_prefix_space", Json.Bool false),
              ("trim_offsets", Json.Bool true),
              ("use_regex", Json.Bool false)
            ]
          ])
        ]),
        ("decoder", Json.Object [("type", Json.String "ByteLevel")]),
        ("model", Json.Object [
          ("type", Json.String "BPE"),
          ("vocab", Json.Object [
            ("1", jInt 0), ("2", jInt 1), ("3", jInt 2), ("12", jInt 3), ("123", jInt 4)
          ]),
          ("merges", Json.Array [Json.String "1 2", Json.String "12 3"])
        ])
      ]
      val tokQwenSplit = Tok.fromHfJson L.defaultLimits (Json.encode qwenSplitHf)
      val qwenDigitIds = Tok.encode {addBos = false, addEos = false} tokQwenSplit "123"

      (* B21: ByteLevel {add_prefix_space = true, use_regex = true} adds leading space *)
      val sp = List.nth (gpt2ByteSyms, 32)
      val bytePrefixHf = Json.Object [
        ("pre_tokenizer", Json.Object [
          ("type", Json.String "ByteLevel"),
          ("add_prefix_space", Json.Bool true),
          ("use_regex", Json.Bool true)
        ]),
        ("decoder", Json.Object [("type", Json.String "ByteLevel")]),
        ("model", Json.Object [
          ("type", Json.String "BPE"),
          ("vocab", Json.Object [
            (sp, jInt 0), ("h", jInt 1), ("i", jInt 2), (sp ^ "h", jInt 3), (sp ^ "hi", jInt 4)
          ]),
          ("merges", Json.Array [Json.String (sp ^ " h"), Json.String (sp ^ "h i")])
        ])
      ]
      val tokBytePrefix = Tok.fromHfJson L.defaultLimits (Json.encode bytePrefixHf)
      val prefixIds = Tok.encode {addBos = false, addEos = false} tokBytePrefix "hi"

      (* TokenizerStream: <0xXX> byte-fallback multi-byte UTF-8 + special tokens + OOB IDs *)
      val hexSyms = List.tabulate (256, fn b =>
        let fun hd n = String.sub ("0123456789ABCDEF", n)
        in "<0x" ^ String.str (hd (b div 16)) ^ String.str (hd (b mod 16)) ^ ">" end)
      val spmStreamTokens = ["<unk>", "<s>", "</s>", spmMeta ^ "hi"] @ hexSyms
      val spmStreamTypes = [2, 3, 3, 1] @ List.tabulate (256, fn _ => 6)
      val spmStreamBytes = G.encode {
        metadata = [
          ("tokenizer.ggml.model", G.KvString "llama"),
          ("tokenizer.ggml.tokens", G.KvArray {elemType = G.KvTypeString, items = List.map G.KvString spmStreamTokens}),
          ("tokenizer.ggml.token_type", G.KvArray {elemType = G.KvTypeInt32, items = List.map (G.KvInt32 o Int32.fromInt) spmStreamTypes}),
          ("tokenizer.ggml.bos_token_id", G.KvUInt32 0w1),
          ("tokenizer.ggml.eos_token_id", G.KvUInt32 0w2),
          ("tokenizer.ggml.unknown_token_id", G.KvUInt32 0w0),
          ("tokenizer.ggml.add_space_prefix", G.KvBool true)
        ],
        tensors = []
      }
      val tokStream = Tok.fromGguf L.defaultLimits (G.inspectSource L.defaultLimits (ByteSource.fromBytes spmStreamBytes))
      val st0 = Tok.newStream {skipSpecial = true} tokStream
      val (cBos, st1) = Tok.feedToken (st0, 1) (* <s> skipped *)
      val (cHi, st2) = Tok.feedToken (st1, 3)  (* "<U+2581>hi" -> "hi" *)
      val (cOob, st3) = Tok.feedToken (st2, 9999) (* OOB ignored cleanly *)
      val (cB1, st4) = Tok.feedToken (st3, 4 + 0xF0)
      val (cB2, st5) = Tok.feedToken (st4, 4 + 0x9F)
      val (cB3, st6) = Tok.feedToken (st5, 4 + 0x9A)
      val (cB4, st7) = Tok.feedToken (st6, 4 + 0x80)
      val (cTrunc, st8) = Tok.feedToken (st7, 4 + 0xF0)
      val cFlush = Tok.flushStream st8
    in
      check ("B20 full Normalize.nfkc on HF Unigram and GGUF SpmBpe",
        nfkcIds = [1, 2, 3, 4, 5, 6]
        andalso nfkcGgufIds = [3, 4, 5, 6]);
      check ("B21 HF Sequence[Split(regex), ByteLevel(use_regex=false)] splits single digits",
        qwenDigitIds = [0, 1, 2]);
      check ("B21 HF ByteLevel add_prefix_space=true prepends space",
        prefixIds = [4]
        andalso Tok.decode {skipSpecial = true} tokBytePrefix prefixIds = " hi");
      check ("TokenizerStream <0xXX> byte-fallback multi-byte UTF-8 + special skip + OOB + flush",
        cBos = "" andalso cHi = "hi" andalso cOob = ""
        andalso cB1 = "" andalso cB2 = "" andalso cB3 = ""
        andalso cB4 = "\240\159\154\128"
        andalso cTrunc = "" andalso cFlush = "\239\191\189")
    end

  fun testAuditHardeningRegressions () =
    let
      val nan32 = Real32.fromLarge IEEEReal.TO_NEAREST (0.0 / 0.0)
      val r32 = Real32.fromLarge IEEEReal.TO_NEAREST

      (* 1. NaN scores in GGUF SpmBpe & Unigram do not crash with IEEEReal.Unordered *)
      val spmNanBytes = G.encode {
        metadata = [
          ("tokenizer.ggml.model", G.KvString "llama"),
          ("tokenizer.ggml.tokens", G.KvArray {
            elemType = G.KvTypeString,
            items = List.map G.KvString ["<unk>", "<s>", "</s>", "a", "b", "ab"]
          }),
          ("tokenizer.ggml.scores", G.KvArray {
            elemType = G.KvTypeFloat32,
            items = [G.KvFloat32 (r32 ~10.0), G.KvFloat32 (r32 ~10.0), G.KvFloat32 (r32 ~10.0),
                     G.KvFloat32 (r32 ~1.0), G.KvFloat32 (r32 ~1.0), G.KvFloat32 nan32]
          }),
          ("tokenizer.ggml.token_type", G.KvArray {
            elemType = G.KvTypeInt32,
            items = List.map (G.KvInt32 o Int32.fromInt) [2, 3, 3, 1, 1, 1]
          }),
          ("tokenizer.ggml.bos_token_id", G.KvUInt32 0w1),
          ("tokenizer.ggml.eos_token_id", G.KvUInt32 0w2),
          ("tokenizer.ggml.unknown_token_id", G.KvUInt32 0w0),
          ("tokenizer.ggml.add_space_prefix", G.KvBool false)
        ],
        tensors = []
      }
      val tokSpmNan = Tok.fromGguf L.defaultLimits (G.inspectSource L.defaultLimits (ByteSource.fromBytes spmNanBytes))
      val spmNanIds = Tok.encode {addBos = false, addEos = false} tokSpmNan "ab"

      val uniNanBytes = G.encode {
        metadata = [
          ("tokenizer.ggml.model", G.KvString "unigram"),
          ("tokenizer.ggml.tokens", G.KvArray {
            elemType = G.KvTypeString,
            items = List.map G.KvString ["<unk>", "a", "b", "ab"]
          }),
          ("tokenizer.ggml.scores", G.KvArray {
            elemType = G.KvTypeFloat32,
            items = [G.KvFloat32 (r32 ~100.0), G.KvFloat32 (r32 ~1.0), G.KvFloat32 (r32 ~1.0), G.KvFloat32 nan32]
          }),
          ("tokenizer.ggml.unknown_token_id", G.KvUInt32 0w0),
          ("tokenizer.ggml.add_space_prefix", G.KvBool false)
        ],
        tensors = []
      }
      val tokUniNan = Tok.fromGguf L.defaultLimits (G.inspectSource L.defaultLimits (ByteSource.fromBytes uniNanBytes))
      val uniNanIds = Tok.encode {addBos = false, addEos = false} tokUniNan "ab"

      (* 2. Empty merge token in GGUF BPE raises FormatError *)
      val badMergeBytes = G.encode {
        metadata = [
          ("tokenizer.ggml.model", G.KvString "gpt2"),
          ("tokenizer.ggml.tokens", G.KvArray {elemType = G.KvTypeString, items = [G.KvString "a", G.KvString "b"]}),
          ("tokenizer.ggml.merges", G.KvArray {elemType = G.KvTypeString, items = [G.KvString "a "]})
        ],
        tensors = []
      }
      val badMergeHdr = G.inspectSource L.defaultLimits (ByteSource.fromBytes badMergeBytes)

      (* 3. GGUF WordPiece missing [UNK] keeps vocabSize/unkId/idToToken consistent *)
      val wpNoUnkBytes = G.encode {
        metadata = [
          ("tokenizer.ggml.model", G.KvString "wordpiece"),
          ("tokenizer.ggml.tokens", G.KvArray {elemType = G.KvTypeString, items = [G.KvString "hello", G.KvString "##s"]})
        ],
        tensors = []
      }
      val tokWpNoUnk = Tok.fromGguf L.defaultLimits (G.inspectSource L.defaultLimits (ByteSource.fromBytes wpNoUnkBytes))
      val wpUnkIds = Tok.encode {addBos = false, addEos = false} tokWpNoUnk "zzz"

      (* 4. HF BPE tokenizer.json with out-of-bounds unk_id becomes NONE; negative added_token raises FormatError *)
      val oobUnkHf = Json.Object [
        ("model", Json.Object [
          ("type", Json.String "BPE"),
          ("unk_id", jInt 999999),
          ("vocab", Json.Object [("a", jInt 0), ("b", jInt 1)]),
          ("merges", Json.Array [])
        ])
      ]
      val tokOobUnk = Tok.fromHfJson L.defaultLimits (Json.encode oobUnkHf)
      val negAddedHf = Json.Object [
        ("added_tokens", Json.Array [
          Json.Object [("id", jInt ~5), ("content", Json.String "<neg>"), ("special", Json.Bool true)]
        ]),
        ("model", Json.Object [
          ("type", Json.String "BPE"),
          ("vocab", Json.Object [("a", jInt 0), ("b", jInt 1)]),
          ("merges", Json.Array [])
        ])
      ]

      (* 5. Empty input encoding/decoding and BOS/EOS boundaries *)
      val emptyNoSpec = Tok.encode {addBos = false, addEos = false} tokSpmNan ""
      val emptyWithSpec = Tok.encode {addBos = true, addEos = true} tokSpmNan ""
      val decEmpty = Tok.decode {skipSpecial = true} tokSpmNan []
      val decOob = Tok.decode {skipSpecial = true} tokSpmNan [~1, 99999]
    in
      check ("NaN scores in SpmBpe & Unigram encode cleanly",
        not (null spmNanIds) andalso uniNanIds = [1, 2]);
      check ("WordPiece without [UNK] keeps vocabSize/unkId/idToToken consistent",
        Tok.vocabSize tokWpNoUnk = 3
        andalso Tok.unkId tokWpNoUnk = SOME 2
        andalso Tok.idToToken tokWpNoUnk 2 = SOME "[UNK]"
        andalso wpUnkIds = [2]);
      check ("HF OOB unk_id becomes NONE",
        not (Option.isSome (Tok.unkId tokOobUnk))
        andalso not (Tok.isSpecialToken tokOobUnk 999999));
      check ("empty input encode/decode and OOB decode IDs",
        emptyNoSpec = []
        andalso emptyWithSpec = [1, 2]
        andalso decEmpty = ""
        andalso decOob = "");
      Expect.raises ("negative added_token id raises FormatError", isErr E.FormatError,
        fn () => ignore (Tok.fromHfJson L.defaultLimits (Json.encode negAddedHf)));
      Expect.raises ("empty merge token raises FormatError", isErr E.FormatError,
        fn () => ignore (Tok.fromGguf L.defaultLimits badMergeHdr))
    end

  val tests =
    Test.describe "llm/tokenizer"
      [Test.it "byte-bpe-gguf-hf-and-stream" testByteBpeGgufAndHfJson,
       Test.it "spm-bpe-unigram-and-wordpiece" testSpmBpeUnigramAndWordPiece,
       Test.it "chat-templates-and-bombs" testChatTemplatesAndBombs,
       Test.it "b20-b21-and-stream-regressions" testB20B21AndStreamRegressions,
       Test.it "audit-hardening-regressions" testAuditHardeningRegressions]
end

structure LlmTokenizerTestsMain =
  Main (struct val name = "llm/tokenizer" val tests = LlmTokenizerTests.tests end)
val () = LlmTokenizerTestsMain.main ()
