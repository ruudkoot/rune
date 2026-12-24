(* Standalone Rune-only example: LLM Subword Tokenizers & Offset Alignment.
   Covers HuggingFace tokenizer.json (BPE, WordPiece, Unigram), pure-SML
   BPE & SentencePiece Unigram EM training (.model protobuf), OpenAI Tiktoken
   (cl100k_base / o200k_base patterns), and byte/char/UTF-16 offset verification. *)
structure LlmTokenizersExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("llm_tokenizers failed: " ^ msg)

  fun vecToList (v : 'a vector) : 'a list =
    Vector.foldr op:: [] v

  fun runHuggingFaceJson () : unit =
    let
      (* 1. HuggingFace BPE tokenizer.json with ByteLevel pre-tokenizer & decoder *)
      val bpeJson =
        "{" ^
        "\"version\":\"1.0\"," ^
        "\"normalizer\":{\"type\":\"NFKC\"}," ^
        "\"pre_tokenizer\":{\"type\":\"ByteLevel\",\"add_prefix_space\":false,\"trim_offsets\":true,\"use_regex\":true}," ^
        "\"model\":{\"type\":\"BPE\",\"vocab\":{" ^
        "\"H\":0,\"e\":1,\"l\":2,\"o\":3,\"\196\160\":4,\"w\":5,\"r\":6,\"d\":7," ^
        "\"He\":8,\"ll\":9,\"llo\":10,\"Hello\":11,\"\196\160w\":12,\"or\":13,\"ld\":14,\"world\":15,\"!\":16" ^
        "},\"merges\":[\"H e\",\"l l\",\"ll o\",\"He llo\",\"\196\160 w\",\"o r\",\"l d\"]}," ^
        "\"decoder\":{\"type\":\"ByteLevel\"}" ^
        "}"
      val bpeTok = Tokenizer.fromJsonString NlpLimits.defaults bpeJson
      val bpeEnc = Tokenizer.encode (bpeTok, Tokenizer.defaultEncodeOptions) "Hello world!"
      val bpeIds = vecToList (Tokenizer.ids bpeEnc)
      val bpeText = Tokenizer.decode (bpeTok, {skipSpecialTokens = true}) bpeIds
      val () = need (bpeText = "Hello world!", "HF BPE round-trip mismatch: " ^ bpeText)

      (* 2. HuggingFace WordPiece tokenizer.json with BertNormalizer & BertPostProcessor *)
      val wpJson =
        "{" ^
        "\"version\":\"1.0\"," ^
        "\"normalizer\":{\"type\":\"BertNormalizer\",\"clean_text\":true,\"handle_chinese_chars\":true,\"strip_accents\":true,\"lowercase\":true}," ^
        "\"pre_tokenizer\":{\"type\":\"BertPreTokenizer\"}," ^
        "\"model\":{\"type\":\"WordPiece\",\"unk_token\":\"[UNK]\",\"continuing_subword_prefix\":\"##\",\"max_input_chars_per_word\":100," ^
        "\"vocab\":{\"[UNK]\":0,\"[CLS]\":1,\"[SEP]\":2,\"play\":3,\"##ing\":4,\"cafe\":5,\"rune\":6}}," ^
        "\"post_processor\":{\"type\":\"BertProcessing\",\"sep\":[\"[SEP]\",2],\"cls\":[\"[CLS]\",1]}," ^
        "\"decoder\":{\"type\":\"WordPiece\",\"prefix\":\"##\",\"cleanup\":true}," ^
        "\"added_tokens\":[{\"id\":1,\"content\":\"[CLS]\",\"special\":true},{\"id\":2,\"content\":\"[SEP]\", \"special\":true}]" ^
        "}"
      val wpTok = Tokenizer.fromJsonString NlpLimits.defaults wpJson
      val wpEnc = Tokenizer.encode (wpTok, Tokenizer.defaultEncodeOptions) "Playing Caf\195\169"
      val wpToks = vecToList (Tokenizer.tokens wpEnc)
      val wpDec = Tokenizer.decode (wpTok, {skipSpecialTokens = true}) (vecToList (Tokenizer.ids wpEnc))
      val () = need (wpToks = ["[CLS]", "play", "##ing", "cafe", "[SEP]"], "HF WordPiece tokens mismatch")
      val () = need (wpDec = "playing cafe", "HF WordPiece decode mismatch: " ^ wpDec)

      (* 3. HuggingFace Unigram tokenizer.json with Metaspace *)
      val uniJson =
        "{" ^
        "\"version\":\"1.0\"," ^
        "\"normalizer\":{\"type\":\"NFKC\"}," ^
        "\"pre_tokenizer\":{\"type\":\"Metaspace\",\"replacement\":\"\226\150\129\",\"prepend_scheme\":\"always\",\"split\":true}," ^
        "\"model\":{\"type\":\"Unigram\",\"unk_id\":0,\"vocab\":[" ^
        "[\"<unk>\",-10.0],[\"\226\150\129\",-2.0],[\"s\",-3.0],[\"m\",-3.0],[\"l\",-3.0]," ^
        "[\"\226\150\129sml\",-0.4],[\"\226\150\129rune\",-0.5],[\"r\",-3.0],[\"u\",-3.0],[\"n\",-3.0],[\"e\",-3.0]" ^
        "]}," ^
        "\"decoder\":{\"type\":\"Metaspace\",\"replacement\":\"\226\150\129\",\"prepend_scheme\":\"always\",\"split\":true}" ^
        "}"
      val uniTok = Tokenizer.fromJsonString NlpLimits.defaults uniJson
      val uniEnc = Tokenizer.encode (uniTok, Tokenizer.defaultEncodeOptions) "sml rune"
      val uniToks = vecToList (Tokenizer.tokens uniEnc)
      val uniDec = Tokenizer.decode (uniTok, {skipSpecialTokens = true}) (vecToList (Tokenizer.ids uniEnc))
      val () = need (uniToks = ["\226\150\129sml", "\226\150\129rune"], "HF Unigram tokens mismatch")
      val () = need (uniDec = "sml rune", "HF Unigram decode mismatch: " ^ uniDec)
    in
      print ("  HF tokenizer.json: BPE=" ^ Int.toString (List.length bpeIds) ^ " toks, "
             ^ "WordPiece=" ^ Int.toString (List.length wpToks) ^ " toks, "
             ^ "Unigram=" ^ Int.toString (List.length uniToks) ^ " toks\n")
    end

  fun runTrainersAndSentencePiece () : unit =
    let
      val corpus = [
        "natural language processing in standard ml",
        "standard ml tokenizers train subword vocabularies",
        "subword tokenization aligns byte and utf16 offsets"
      ]
      (* Train pure-SML BPE model *)
      val bpeModel = BpeTokenizer.trainBpe NlpLimits.defaults {
        vocabSize = 64,
        minFrequency = 1,
        specialTokens = ["<unk>", "<s>", "</s>"],
        continuingSubwordPrefix = NONE,
        endOfWordSuffix = NONE,
        byteLevel = true,
        unkToken = SOME "<unk>"
      } corpus
      val bpeIn = BpeTokenizer.byteLevelEncode "standard subword"
      val bpeIds = BpeTokenizer.encodeBpe bpeModel bpeIn
      val bpeOut = BpeTokenizer.byteLevelDecode (BpeTokenizer.decodeBpe bpeModel bpeIds)
      val () = need (bpeOut = "standard subword", "Trained BPE round-trip failed")

      (* Train SentencePiece Unigram EM model & serialize to .model protobuf *)
      val sp = SentencePiece.trainUnigram {
        vocabSize = 48,
        seedMultiplier = 4,
        shrinkingFactor = 0.75,
        numSubIterations = 2,
        characterCoverage = 1.0,
        unkToken = "<unk>",
        specialTokens = ["<s>", "</s>"]
      } corpus
      val modelBytes = SentencePiece.toModelBytes sp
      val spReloaded = SentencePiece.fromModelBytes NlpLimits.defaults modelBytes
      val spIds = SentencePiece.encodeIds spReloaded "standard ml"
      val spSample = SentencePiece.encodeSample spReloaded {nbestSize = 4, alpha = 0.5, seed = 0w42} "standard ml"
      val spDec = SentencePiece.decodeIds spReloaded spIds
      val spSampleDec = SentencePiece.decodeIds spReloaded spSample
      val hfFromSp = SentencePiece.toTokenizer spReloaded
      val () = need (spDec = "standard ml" andalso spSampleDec = "standard ml",
                     "SentencePiece decode mismatch: " ^ spDec)
      val () = need (Tokenizer.vocabSize hfFromSp = SentencePiece.vocabSize spReloaded,
                     "SentencePiece.toTokenizer vocab size mismatch")
    in
      print ("  Trainers: BPE vocab=" ^ Int.toString (BpeTokenizer.vocabSize bpeModel)
             ^ ", SentencePiece Unigram vocab=" ^ Int.toString (SentencePiece.vocabSize spReloaded)
             ^ " (.model=" ^ Int.toString (Word8Vector.length modelBytes) ^ " bytes)\n")
    end

  fun buildByteFallbackRankStr (merges : (string * int) list) : string =
    let
      val base =
        List.tabulate (256, fn b =>
          let val s = String.str (Char.chr b)
          in Base64.encodeString s ^ " " ^ Int.toString b ^ "\n" end)
      val extra =
        List.map (fn (tok, rank) =>
          Base64.encodeString tok ^ " " ^ Int.toString rank ^ "\n") merges
    in
      String.concat (base @ extra)
    end

  fun runTiktokenAndOffsets () : unit =
    let
      val rankStr = buildByteFallbackRankStr [
        ("He", 256), ("ll", 257), ("llo", 258), ("Hello", 259),
        (" c", 260), (" ca", 261), (" caf", 262), ("\195\169", 263), (" caf\195\169", 264),
        ("\240\159", 265), ("\240\159\152", 266), ("\240\159\152\128", 267),
        ("\226\130", 268), ("\226\130\172", 269),
        ("\230\151", 270), ("\230\151\165", 271),
        ("\230\156", 272), ("\230\156\172", 273),
        ("\232\170", 274), ("\232\170\158", 275)
      ]
      val tkCl100k = Tiktoken.fromRankString {
        limits = NlpLimits.defaults,
        pattern = Tiktoken.presetPattern Tiktoken.Cl100kBase,
        specialTokens = Tiktoken.presetSpecialTokens Tiktoken.Cl100kBase
      } rankStr
      val tkO200k = Tiktoken.fromRankString {
        limits = NlpLimits.defaults,
        pattern = Tiktoken.presetPattern Tiktoken.O200kBase,
        specialTokens = Tiktoken.presetSpecialTokens Tiktoken.O200kBase
      } rankStr

      (* Multilingual text with ASCII, accented Latin, astral emoji, Euro sign, and CJK *)
      val sample = "Hello caf\195\169 \240\159\152\128 \226\130\172\n\230\151\165\230\156\172\232\170\158"
      val encCl = Tiktoken.encodeWithOffsets tkCl100k sample
      val encO200 = Tiktoken.encodeWithOffsets tkO200k sample
      val idsCl = Tiktoken.encode tkCl100k sample
      val decCl = Tiktoken.decode tkCl100k idsCl
      val decO200 = Tiktoken.decode tkO200k (Tiktoken.encode tkO200k sample)
      val () = need (decCl = sample andalso decO200 = sample, "Tiktoken multilingual decode mismatch")

      (* Verify byte <-> char (scalar) <-> UTF-16 <-> (line, col) offsets *)
      val om = NlpSpan.buildOffsetMap sample
      val emojiStartByte = 12 (* "Hello "(6) + "cafe_acc"(5) + " "(1) = 12 *)
      val emojiEndByte = emojiStartByte + 4
      val emojiCharStart = NlpSpan.byteToChar (om, emojiStartByte)
      val emojiCharEnd = NlpSpan.byteToChar (om, emojiEndByte)
      val emojiUtf16Start = NlpSpan.byteToUtf16 (om, emojiStartByte)
      val emojiUtf16End = NlpSpan.byteToUtf16 (om, emojiEndByte)
      val cjkLineCol = NlpSpan.byteToLineCol (om, emojiEndByte + 5) (* after " EUR\n" *)
      val () = need (emojiCharEnd - emojiCharStart = 1, "Astral emoji must be 1 Unicode scalar")
      val () = need (emojiUtf16End - emojiUtf16Start = 2, "Astral emoji must be 2 UTF-16 code units")
      val () = need (#line cjkLineCol = 2 andalso #col cjkLineCol = 1, "Expected CJK start at line 2 col 1")

      (* Verify every Tiktoken offset slice aligns back into sample *)
      val spanOk =
        Vector.foldl (fn ((_, sp), acc) =>
          let
            val cs = NlpSpan.byteSpanToCharSpan (om, sp)
            val bs = NlpSpan.charSpanToByteSpan (om, cs)
            val sub = NlpSpan.slice (sample, sp)
          in
            acc andalso bs = sp andalso String.size sub > 0
          end) true encCl
      val () = need (spanOk, "Tiktoken offset round-trip failed")
    in
      print ("  Tiktoken & offsets: cl100k=" ^ Int.toString (Vector.length encCl)
             ^ " toks, o200k=" ^ Int.toString (Vector.length encO200)
             ^ " toks (bytes=" ^ Int.toString (NlpSpan.byteLength om)
             ^ ", chars=" ^ Int.toString (NlpSpan.charLength om)
             ^ ", utf16=" ^ Int.toString (NlpSpan.utf16Length om) ^ ")\n")
    end

  fun main () : unit =
    let
      val () = print "nlp/llm_tokenizers:\n"
      val () = runHuggingFaceJson ()
      val () = runTrainersAndSentencePiece ()
      val () = runTiktokenAndOffsets ()
    in
      print "PASS nlp/llm_tokenizers\n"
    end
end

val () = LlmTokenizersExample.main ()
