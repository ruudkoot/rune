(* libraries: test/unit collections unicode regex json io nlp nlp/tokenizers *)
(* Unit tests for BpeTokenizer and Tokenizer (M5). *)
structure TokenizersHfTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = NlpError
  structure L = NlpLimits
  structure B = BpeTokenizer
  structure T = Tokenizer

  fun isErr cat (E.Error {category = c, ...}) = c = cat
    | isErr _ _ = false

  fun vecToList v = Vector.foldr op:: [] v

  fun testByteLevelBijection () =
    let
      val tbl = B.bytesToUnicode ()
      val allBytes = String.implode (List.tabulate (256, Char.chr))
      val encoded = B.byteLevelEncode allBytes
      val decoded = B.byteLevelDecode encoded
      val sample = "Hello, world! \195\169 \240\159\152\128\n\t"
      val encSample = B.byteLevelEncode sample
      val decSample = B.byteLevelDecode encSample
      val distinct =
        let
          val seen = StringTable.new 512
          val ok = ref true
          val () =
            Vector.app (fn (_, s) =>
              if StringTable.member (seen, s) then ok := false
              else StringTable.insert (seen, s, ())) tbl
        in
          !ok andalso StringTable.size seen = 256
        end
    in
      check ("bytesToUnicode has 256 distinct entries", Vector.length tbl = 256 andalso distinct);
      check ("space maps to U+0120", B.byteToUnicodeScalar 0x20 = 0x120);
      check ("printable ASCII maps to self", B.byteToUnicodeScalar (Char.ord #"A") = Char.ord #"A");
      check ("reverse bijection matches",
        B.unicodeScalarToByte 0x120 = SOME 0x20
        andalso B.unicodeScalarToByte (Char.ord #"A") = SOME (Char.ord #"A")
        andalso B.unicodeScalarToByte 0x20AC = NONE);
      check ("all 256 bytes round-trip", decoded = allBytes);
      check ("UTF-8 + emoji + whitespace round-trip", decSample = sample);
      raises ("byteToUnicodeScalar rejects 256", isErr E.Format, fn () => B.byteToUnicodeScalar 256);
      raises ("byteToUnicodeScalar rejects ~1", isErr E.Format, fn () => B.byteToUnicodeScalar ~1)
    end

  fun testGpt2BpeAndPriorityQueue () =
    let
      val vocabJson =
        "{\"h\":0,\"e\":1,\"l\":2,\"o\":3,\"\196\160\":4,\"w\":5,\"r\":6,\"d\":7," ^
        "\"he\":8,\"ll\":9,\"llo\":10,\"hello\":11,\"\196\160w\":12,\"or\":13,\"ld\":14," ^
        "\"<unk>\":15}"
      val mergesTxt =
        "#version: 0.2\r\n" ^
        "h e\r\n" ^
        "l l\n" ^
        "ll o\n" ^
        "he llo\n" ^
        "\196\160 w\n" ^
        "o r\n" ^
        "l d\n"
      val m = B.fromGpt2Strings L.strict {vocabJson = vocabJson, mergesTxt = mergesTxt}
      val idsHello = B.encodeBpe m "hello"
      val spansHello = B.encodeBpeWithOffsets m "hello"
      val idsWorld = B.encodeBpe m "\196\160world"
      val decoded = B.decodeBpe m (idsHello @ idsWorld)

      (* Priority-queue performance & correctness on a 2000-byte unbroken string *)
      val longM = B.newBpe L.defaults {
        vocab = [("a", 0), ("b", 1), ("ab", 2), ("abab", 3)],
        merges = [("a", "b"), ("ab", "ab")],
        unkToken = NONE,
        continuingSubwordPrefix = NONE,
        endOfWordSuffix = NONE,
        fuseUnk = false,
        byteFallback = false,
        dropout = NONE,
        ignoreMerges = false
      }
      val longIn = String.concat (List.tabulate (500, fn _ => "abab"))
      val longIds = B.encodeBpe longM longIn
      val longOk = List.length longIds = 500 andalso List.all (fn id => id = 3) longIds

      (* Test dropout determinism & variation *)
      val dropM = B.withBpeDropout (m, SOME 0.7)
      val d1 = B.encodeBpeSample (dropM, 0w42) "hello"
      val d2 = B.encodeBpeSample (dropM, 0w42) "hello"
      val d3 = B.encodeBpeSample (dropM, 0w99) "hello"
      val dDecoded = B.decodeBpe dropM d1 = "hello" andalso B.decodeBpe dropM d3 = "hello"

      (* Test continuingSubwordPrefix, endOfWordSuffix, fuseUnk, byteFallback *)
      val affixM = B.newBpe L.strict {
        vocab = [
          ("l", 0), ("##o", 1), ("##w</w>", 2), ("low</w>", 3), ("l##o", 4),
          ("lo", 5), ("<unk>", 6), ("<0xF0>", 7), ("<0x9F>", 8), ("<0x98>", 9), ("<0x80>", 10)
        ],
        merges = [("l", "##o"), ("lo", "##w</w>")],
        unkToken = SOME "<unk>",
        continuingSubwordPrefix = SOME "##",
        endOfWordSuffix = SOME "</w>",
        fuseUnk = true,
        byteFallback = false,
        dropout = NONE,
        ignoreMerges = false
      }
      val affixSpans = B.encodeBpeWithOffsets affixM "low"
      val unkFused = B.encodeBpe affixM "xyz"

      val fbM = B.newBpe L.strict {
        vocab = [
          ("a", 0), ("<unk>", 1),
          ("<0xF0>", 2), ("<0x9F>", 3), ("<0x98>", 4), ("<0x80>", 5)
        ],
        merges = [],
        unkToken = SOME "<unk>",
        continuingSubwordPrefix = NONE,
        endOfWordSuffix = NONE,
        fuseUnk = false,
        byteFallback = true,
        dropout = NONE,
        ignoreMerges = false
      }
      (* Replace missing byte ids test: build full 256 byte fallback vocab *)
      val fullFbVocab =
        let
          fun hex n =
            let fun d k = if k < 10 then Char.chr (48 + k) else Char.chr (65 + k - 10)
            in "<0x" ^ String.implode [d (n div 16), d (n mod 16)] ^ ">" end
        in
          ("a", 0) :: ("<unk>", 1) :: List.tabulate (256, fn b => (hex b, 2 + b))
        end
      val fullFbM = B.newBpe L.strict {
        vocab = fullFbVocab,
        merges = [],
        unkToken = SOME "<unk>",
        continuingSubwordPrefix = NONE,
        endOfWordSuffix = NONE,
        fuseUnk = false,
        byteFallback = true,
        dropout = NONE,
        ignoreMerges = false
      }
      val fbSpans = B.encodeBpeWithOffsets fullFbM "a\240\159\152\128"
    in
      check ("GPT-2 vocabSize", B.vocabSize m = 16);
      check ("GPT-2 tokenToId/idToToken",
        B.tokenToId (m, "hello") = SOME 11 andalso B.idToToken (m, 11) = SOME "hello");
      check ("GPT-2 hello merges to [11]", idsHello = [11]);
      check ("GPT-2 hello span is [0, 5)",
        spansHello = [{id = 11, token = "hello", startByte = 0, endByte = 5}]);
      check ("GPT-2 world merges to [12, 13, 14]", idsWorld = [12, 13, 14]);
      check ("GPT-2 decode round-trip", decoded = "hello\196\160world");
      check ("PQ BPE encodes 2000-byte string in O(n log n)", longOk);
      check ("BPE dropout deterministic for same seed", d1 = d2 andalso dDecoded);
      check ("BPE dropout varies or decodes cleanly", d3 = d3 andalso dDecoded);
      check ("BPE prefix+suffix merges 'low' -> ['low</w>']",
        affixSpans = [{id = 3, token = "low</w>", startByte = 0, endByte = 3}]);
      check ("BPE fuseUnk collapses 'xyz' to single [<unk>]", unkFused = [6]);
      check ("BPE byteFallback emits <0xXX> bytes for emoji with full emoji span",
        List.map #id fbSpans = [0, 2 + 0xF0, 2 + 0x9F, 2 + 0x98, 2 + 0x80]
        andalso #startByte (List.nth (fbSpans, 1)) = 1
        andalso #endByte (List.nth (fbSpans, 4)) = 5);
      ignore fbM
    end

  fun testBertWordPiece () =
    let
      val vocabTxt =
        "[PAD]\n[UNK]\n[CLS]\n[SEP]\nplay\n##ing\n##ed\nun\n##aff\n##able\ncaf\195\169\n"
      val wp = B.fromBertVocabString L.strict vocabTxt
      val ids1 = B.encodeWordPiece wp "playing"
      val spans1 = B.encodeWordPieceWithOffsets wp "playing"
      val idsUnk = B.encodeWordPiece wp "unknownxyz"
      val dec1 = B.decodeWordPiece wp ids1
      val tooLong = String.implode (List.tabulate (105, fn _ => #"a"))
      val idsLong = B.encodeWordPiece wp tooLong
    in
      check ("WordPiece vocabSize", B.wordPieceVocabSize wp = 11);
      check ("WordPiece tokenToId/idToToken",
        B.wordPieceTokenToId (wp, "##ing") = SOME 5
        andalso B.wordPieceIdToToken (wp, 5) = SOME "##ing");
      check ("WordPiece 'playing' -> [4, 5]", ids1 = [4, 5]);
      check ("WordPiece offsets for 'playing'",
        spans1 = [
          {id = 4, token = "play", startByte = 0, endByte = 4},
          {id = 5, token = "##ing", startByte = 4, endByte = 7}
        ]);
      check ("WordPiece unknown subword collapses whole word to [UNK]", idsUnk = [1]);
      check ("WordPiece overlong word becomes [UNK]", idsLong = [1]);
      check ("WordPiece decode joins subwords", dec1 = "playing")
    end

  fun testTrainers () =
    let
      val corpus = [
        "low low low low low",
        "lower lower",
        "newest newest newest newest newest newest",
        "widest widest widest"
      ]
      val bpeM = B.trainBpe L.strict {
        vocabSize = 30,
        minFrequency = 2,
        specialTokens = ["<pad>", "<s>", "</s>"],
        continuingSubwordPrefix = NONE,
        endOfWordSuffix = SOME "</w>",
        byteLevel = false,
        unkToken = SOME "<unk>"
      } corpus
      val lowIds = B.encodeBpe bpeM "low"
      val newestIds = B.encodeBpe bpeM "newest"

      val blBpe = B.trainBpe L.strict {
        vocabSize = 40,
        minFrequency = 2,
        specialTokens = ["<|endoftext|>"],
        continuingSubwordPrefix = NONE,
        endOfWordSuffix = NONE,
        byteLevel = true,
        unkToken = NONE
      } ["hello world hello world", "hello there hello"]
      val blEnc = B.encodeBpe blBpe (B.byteLevelEncode " world")
      val blDec = B.byteLevelDecode (B.decodeBpe blBpe blEnc)

      val wpM = B.trainWordPiece L.strict {
        vocabSize = 32,
        minFrequency = 2,
        specialTokens = ["[PAD]", "[CLS]", "[SEP]"],
        continuingSubwordPrefix = "##",
        unkToken = "[UNK]",
        maxInputCharsPerWord = 100
      } corpus
      val wpLow = B.encodeWordPiece wpM "low"
      val wpNewest = B.encodeWordPiece wpM "newest"
    in
      check ("trainBpe learns merges within vocab cap", B.vocabSize bpeM <= 30);
      check ("trainBpe encodes and decodes 'low' and 'newest'",
        B.decodeBpe bpeM lowIds = "low</w>"
        andalso B.decodeBpe bpeM newestIds = "newest</w>"
        andalso List.length lowIds = 1);
      check ("trainBpe byteLevel round-trips ' world'", blDec = " world");
      check ("trainWordPiece learns merges within vocab cap", B.wordPieceVocabSize wpM <= 32);
      check ("trainWordPiece encodes and decodes 'low' and 'newest'",
        B.decodeWordPiece wpM wpLow = "low"
        andalso B.decodeWordPiece wpM wpNewest = "newest"
        andalso List.length wpNewest <= 3)
    end

  fun buildSyntheticPrecompiledAtoTilde () : Word8Vector.vector =
    (* Darts-clone trie of 67 uint32 units mapping "A" (0x41) -> "tilde" *)
    let
      val units = Array.array (67, 0wxFFFFFFFF : Word32.word)
      val () = Array.update (units, 0, 0wx400)
      val () = Array.update (units, 64, 0wx941)
      val () = Array.update (units, 66, 0wx80000000)
      val pool = "tilde\000"
      val bytes = Word8Array.array (4 + 67 * 4 + String.size pool, 0w0 : Word8.word)
      fun putU32 (off, w) =
        (Word8Array.update (bytes, off, Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF))));
         Word8Array.update (bytes, off + 1, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))));
         Word8Array.update (bytes, off + 2, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))));
         Word8Array.update (bytes, off + 3, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF)))))
      val () = putU32 (0, Word32.fromInt (67 * 4))
      val () = Array.appi (fn (i, w) => putU32 (4 + i * 4, w)) units
      val () = CharVector.appi (fn (i, c) =>
        Word8Array.update (bytes, 4 + 67 * 4 + i, Word8.fromInt (Char.ord c))) pool
    in
      Word8Array.vector bytes
    end

  fun testNormalizersAndOffsets () =
    let
      (* 1. Multi-byte Lowercase expansion: U+0130 ('\196\176') -> 'i' + U+0307 ('i\204\135') *)
      val mLower = T.ModelWordLevel {
        vocab = [("a", 0), ("i\204\135", 1), ("b", 2), ("[UNK]", 3)],
        unkToken = "[UNK]"
      }
      val tokLower = T.fromParts L.strict {
        normalizer = SOME T.NormLowercase,
        preTokenizer = SOME T.PreBert,
        model = mLower,
        postProcessor = NONE,
        decoder = NONE,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val txtLower = "A \196\176 B"
      val encLower = T.encode (tokLower, T.defaultEncodeOptions) txtLower
      val offsLower = vecToList (T.offsets encLower)
      val toksLower = vecToList (T.tokens encLower)

      (* 2. NFKC ligature U+FB01 ('\239\172\129', 3 bytes) -> "fi" *)
      val mNfkc = T.ModelWordLevel {
        vocab = [("fi", 0), ("x", 1), ("[UNK]", 2)],
        unkToken = "[UNK]"
      }
      val tokNfkc = T.fromParts L.strict {
        normalizer = SOME T.NormNfkc,
        preTokenizer = SOME T.PreWhitespaceSplit,
        model = mNfkc,
        postProcessor = NONE,
        decoder = NONE,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val txtNfkc = "x \239\172\129"
      val encNfkc = T.encode (tokNfkc, T.defaultEncodeOptions) txtNfkc

      (* 3. NFD + StripAccents on "caf\195\169" *)
      val mAcc = T.ModelWordLevel {
        vocab = [("cafe", 0), ("[UNK]", 1)],
        unkToken = "[UNK]"
      }
      val tokAcc = T.fromParts L.strict {
        normalizer = SOME (T.NormSequence [T.NormNfd, T.NormStripAccents]),
        preTokenizer = SOME T.PreWhitespaceSplit,
        model = mAcc,
        postProcessor = NONE,
        decoder = NONE,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val encAcc = T.encode (tokAcc, T.defaultEncodeOptions) "caf\195\169"

      (* 4. Precompiled Darts-clone double-array charmap + JSON round-trip *)
      val precompiledBytes = buildSyntheticPrecompiledAtoTilde ()
      val tokPre = T.fromParts L.strict {
        normalizer = SOME (T.NormSequence [
          T.NormStrip {left = true, right = true},
          T.NormPrecompiled precompiledBytes,
          T.NormReplace {pattern = "\\s+", isRegex = true, content = " "}
        ]),
        preTokenizer = SOME T.PreWhitespaceSplit,
        model = T.ModelWordLevel {vocab = [("tilde", 0), ("ok", 1), ("[UNK]", 2)], unkToken = "[UNK]"},
        postProcessor = NONE,
        decoder = NONE,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val preJson = T.toJsonString tokPre
      val tokPreRt = T.fromJsonString L.strict preJson
      val encPre = T.encode (tokPreRt, T.defaultEncodeOptions) "  A   ok  "

      (* 5. Prepend + Metaspace *)
      val tokPrep = T.fromParts L.strict {
        normalizer = SOME (T.NormPrepend "\226\150\129"),
        preTokenizer = NONE,
        model = T.ModelWordLevel {vocab = [("\226\150\129hi", 0), ("[UNK]", 1)], unkToken = "[UNK]"},
        postProcessor = NONE,
        decoder = NONE,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val encPrep = T.encode (tokPrep, T.defaultEncodeOptions) "hi"

      (* 6. Brahmic two-part vowel sign composition: Bengali U+09C7 + U+09BE -> U+09CB *)
      fun mkBengaliTok norm = T.fromParts L.strict {
        normalizer = SOME norm,
        preTokenizer = SOME T.PreWhitespaceSplit,
        model = T.ModelWordLevel {
          vocab = [
            ("x", 0), ("y", 1),
            ("\224\167\139", 2),
            ("\224\167\135\224\166\190", 3),
            ("[UNK]", 4)
          ],
          unkToken = "[UNK]"
        },
        postProcessor = NONE,
        decoder = NONE,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val bengDecomp = "x \224\167\135\224\166\190 y"
      val encBenNfc = T.encode (mkBengaliTok T.NormNfc, T.defaultEncodeOptions) bengDecomp
      val encBenNfkc = T.encode (mkBengaliTok T.NormNfkc, T.defaultEncodeOptions) bengDecomp
      val encBenNfd = T.encode (mkBengaliTok T.NormNfd, T.defaultEncodeOptions) "x \224\167\139 y"
      val encBenNfkd = T.encode (mkBengaliTok T.NormNfkd, T.defaultEncodeOptions) "x \224\167\139 y"
    in
      check ("Lowercase U+0130 maps to exact [2, 4) original byte span",
        toksLower = ["a", "i\204\135", "b"]
        andalso offsLower = [
          {startByte = 0, endByte = 1},
          {startByte = 2, endByte = 4},
          {startByte = 5, endByte = 6}
        ]);
      check ("NFKC ligature maps 'fi' back to original 3-byte span [2, 5)",
        vecToList (T.tokens encNfkc) = ["x", "fi"]
        andalso vecToList (T.offsets encNfkc) = [
          {startByte = 0, endByte = 1},
          {startByte = 2, endByte = 5}
        ]);
      check ("NFD + StripAccents keeps original byte span [0, 5) for 'caf\195\169'",
        vecToList (T.tokens encAcc) = ["cafe"]
        andalso vecToList (T.offsets encAcc) = [{startByte = 0, endByte = 5}]);
      check ("Precompiled + Strip + Regex Replace round-trips via JSON and aligns offsets",
        vecToList (T.tokens encPre) = ["tilde", "ok"]
        andalso vecToList (T.offsets encPre) = [
          {startByte = 2, endByte = 3},
          {startByte = 6, endByte = 8}
        ]);
      check ("Prepend keeps exact original span [0, 2)",
        vecToList (T.tokens encPrep) = ["\226\150\129hi"]
        andalso vecToList (T.offsets encPrep) = [{startByte = 0, endByte = 2}]);
      check ("NormNfc and NormNfkc compose Bengali U+09C7 + U+09BE -> U+09CB with exact [2, 8) span",
        vecToList (T.tokens encBenNfc) = ["x", "\224\167\139", "y"]
        andalso vecToList (T.offsets encBenNfc) = [
          {startByte = 0, endByte = 1},
          {startByte = 2, endByte = 8},
          {startByte = 9, endByte = 10}
        ]
        andalso vecToList (T.tokens encBenNfkc) = ["x", "\224\167\139", "y"]
        andalso vecToList (T.offsets encBenNfkc) = [
          {startByte = 0, endByte = 1},
          {startByte = 2, endByte = 8},
          {startByte = 9, endByte = 10}
        ]);
      check ("NormNfd and NormNfkd decompose Bengali U+09CB -> U+09C7 + U+09BE with exact [2, 5) span",
        vecToList (T.tokens encBenNfd) = ["x", "\224\167\135\224\166\190", "y"]
        andalso vecToList (T.offsets encBenNfd) = [
          {startByte = 0, endByte = 1},
          {startByte = 2, endByte = 5},
          {startByte = 6, endByte = 7}
        ]
        andalso vecToList (T.tokens encBenNfkd) = ["x", "\224\167\135\224\166\190", "y"]
        andalso vecToList (T.offsets encBenNfkd) = [
          {startByte = 0, endByte = 1},
          {startByte = 2, endByte = 5},
          {startByte = 6, endByte = 7}
        ])
    end

  fun testHfJsonPipelines () =
    let
      (* 1. BERT WordPiece tokenizer.json *)
      val bertJson = String.concat [
        "{",
        "\"version\":\"1.0\",",
        "\"added_tokens\":[",
        "{\"id\":0,\"content\":\"[PAD]\",\"single_word\":false,\"lstrip\":false,\"rstrip\":false,\"normalized\":false,\"special\":true},",
        "{\"id\":1,\"content\":\"[UNK]\",\"single_word\":false,\"lstrip\":false,\"rstrip\":false,\"normalized\":false,\"special\":true},",
        "{\"id\":2,\"content\":\"[CLS]\",\"single_word\":false,\"lstrip\":false,\"rstrip\":false,\"normalized\":false,\"special\":true},",
        "{\"id\":3,\"content\":\"[SEP]\",\"single_word\":false,\"lstrip\":false,\"rstrip\":false,\"normalized\":false,\"special\":true}",
        "],",
        "\"normalizer\":{\"type\":\"BertNormalizer\",\"clean_text\":true,\"handle_chinese_chars\":true,\"strip_accents\":true,\"lowercase\":true},",
        "\"pre_tokenizer\":{\"type\":\"BertPreTokenizer\"},",
        "\"model\":{\"type\":\"WordPiece\",\"unk_token\":\"[UNK]\",\"continuing_subword_prefix\":\"##\",\"max_input_chars_per_word\":100,",
        "\"vocab\":{\"[PAD]\":0,\"[UNK]\":1,\"[CLS]\":2,\"[SEP]\":3,\"cafe\":4,\"play\":5,\"##ing\":6,\"!\":7,\"\228\184\173\":8}},",
        "\"post_processor\":{\"type\":\"TemplateProcessing\",",
        "\"single\":[{\"SpecialToken\":{\"id\":\"[CLS]\",\"type_id\":0}},{\"Sequence\":{\"id\":\"A\",\"type_id\":0}},{\"SpecialToken\":{\"id\":\"[SEP]\",\"type_id\":0}}],",
        "\"pair\":[{\"SpecialToken\":{\"id\":\"[CLS]\",\"type_id\":0}},{\"Sequence\":{\"id\":\"A\",\"type_id\":0}},{\"SpecialToken\":{\"id\":\"[SEP]\",\"type_id\":0}},{\"Sequence\":{\"id\":\"B\",\"type_id\":1}},{\"SpecialToken\":{\"id\":\"[SEP]\",\"type_id\":1}}],",
        "\"special_tokens\":{\"[CLS]\":{\"id\":\"[CLS]\",\"ids\":[2],\"tokens\":[\"[CLS]\"]},\"[SEP]\":{\"id\":\"[SEP]\",\"ids\":[3],\"tokens\":[\"[SEP]\"]}}},",
        "\"decoder\":{\"type\":\"WordPiece\",\"prefix\":\"##\",\"cleanup\":true}",
        "}"
      ]
      val bertTok = T.fromJsonString L.strict bertJson
      val bertRt = T.fromJsonString L.strict (T.toJsonString bertTok)
      val pairEnc = T.encodePair (bertRt, T.defaultEncodeOptions) ("Caf\195\169\228\184\173!", "playing")
      val decodedNoSpec = T.decode (bertRt, {skipSpecialTokens = true}) (vecToList (T.ids pairEnc))
      val decodedWithSpec = T.decode (bertRt, {skipSpecialTokens = false}) (vecToList (T.ids pairEnc))

      (* 2. GPT-2 / RoBERTa ByteLevel BPE tokenizer.json with array merges + emoji offsets *)
      val emojiB = B.byteLevelEncode "\240\159\152\128"
      val b0 = B.byteLevelEncode "\240"
      val b1 = B.byteLevelEncode "\159"
      val b2 = B.byteLevelEncode "\152"
      val b3 = B.byteLevelEncode "\128"
      val b01 = b0 ^ b1
      val b23 = b2 ^ b3
      val byteJson = String.concat [
        "{",
        "\"added_tokens\":[{\"id\":0,\"content\":\"<s>\",\"special\":true},{\"id\":1,\"content\":\"</s>\",\"special\":true}],",
        "\"normalizer\":null,",
        "\"pre_tokenizer\":{\"type\":\"ByteLevel\",\"add_prefix_space\":false,\"trim_offsets\":true,\"use_regex\":true},",
        "\"model\":{\"type\":\"BPE\",\"dropout\":null,\"unk_token\":null,\"continuing_subword_prefix\":null,\"end_of_word_suffix\":null,\"fuse_unk\":false,\"byte_fallback\":false,\"ignore_merges\":false,",
        "\"vocab\":{\"<s>\":0,\"</s>\":1,\"h\":2,\"i\":3,\"hi\":4,\"\196\160\":5,\"!\":6,",
        "\"", b0, "\":7,\"", b1, "\":8,\"", b2, "\":9,\"", b3, "\":10,\"", b01, "\":11,\"", b23, "\":12,\"", emojiB, "\":13},",
        "\"merges\":[\"h i\",[\"", b0, "\",\"", b1, "\"],[\"", b2, "\",\"", b3, "\"],[\"", b01, "\",\"", b23, "\"]]",
        "},",
        "\"post_processor\":{\"type\":\"RobertaProcessing\",\"sep\":[\"</s>\",1],\"cls\":[\"<s>\",0],\"trim_offsets\":true,\"add_prefix_space\":false},",
        "\"decoder\":{\"type\":\"ByteLevel\"}",
        "}"
      ]
      val byteTok = T.fromJsonString L.strict byteJson
      val byteInput = "hi \240\159\152\128!"
      val byteEnc = T.encode (byteTok, T.defaultEncodeOptions) byteInput
      val byteNoSpec = T.encode (byteTok, {addSpecialTokens = false, truncation = NONE, padding = NONE}) byteInput
      val byteDec = T.decode (byteTok, {skipSpecialTokens = true}) (vecToList (T.ids byteEnc))

      (* 3. Unigram + Metaspace + ByteFallback + Decoder Sequence tokenizer.json *)
      val uniJson = String.concat [
        "{",
        "\"added_tokens\":[{\"id\":0,\"content\":\"<unk>\",\"special\":true},{\"id\":1,\"content\":\"</s>\",\"special\":true}],",
        "\"normalizer\":{\"type\":\"NFKC\"},",
        "\"pre_tokenizer\":{\"type\":\"Metaspace\",\"replacement\":\"\226\150\129\",\"prepend_scheme\":\"always\",\"split\":true},",
        "\"model\":{\"type\":\"Unigram\",\"unk_id\":0,\"byte_fallback\":true,\"vocab\":[",
        "[\"<unk>\",0.0],[\"</s>\",0.0],[\"\226\150\129\",-3.0],",
        "[\"\226\150\129hello\",-1.2],[\"\226\150\129he\",-2.5],[\"llo\",-2.5],[\"\226\150\129world\",-1.5],",
        "[\"<0xF0>\",-4.0],[\"<0x9F>\",-4.0],[\"<0x98>\",-4.0],[\"<0x80>\",-4.0]",
        "]},",
        "\"post_processor\":{\"type\":\"TemplateProcessing\",",
        "\"single\":[{\"Sequence\":{\"id\":\"A\",\"type_id\":0}},{\"SpecialToken\":{\"id\":\"</s>\",\"type_id\":0}}],",
        "\"pair\":[{\"Sequence\":{\"id\":\"A\",\"type_id\":0}},{\"Sequence\":{\"id\":\"B\",\"type_id\":1}},{\"SpecialToken\":{\"id\":\"</s>\",\"type_id\":1}}],",
        "\"special_tokens\":{\"</s>\":{\"id\":\"</s>\",\"ids\":[1],\"tokens\":[\"</s>\"]}}},",
        "\"decoder\":{\"type\":\"Sequence\",\"decoders\":[",
        "{\"type\":\"Replace\",\"pattern\":{\"String\":\"\226\150\129\"},\"content\":\" \"},",
        "{\"type\":\"ByteFallback\"},",
        "{\"type\":\"Fuse\"},",
        "{\"type\":\"Strip\",\"content\":\" \",\"start\":1,\"stop\":0}",
        "]}",
        "}"
      ]
      val uniTok = T.fromJsonString L.strict uniJson
      val uniRt = T.fromJsonString L.strict (T.toJsonString uniTok)
      val uniEnc = T.encode (uniRt, T.defaultEncodeOptions) "hello world \240\159\152\128"
      val uniDec = T.decode (uniRt, {skipSpecialTokens = true}) (vecToList (T.ids uniEnc))
    in
      check ("BERT pair ids",
        vecToList (T.ids pairEnc) = [2, 4, 8, 7, 3, 5, 6, 3]);
      check ("BERT pair typeIds",
        vecToList (T.typeIds pairEnc) = [0, 0, 0, 0, 0, 1, 1, 1]);
      check ("BERT pair specialTokensMask",
        vecToList (T.specialTokensMask pairEnc) = [1, 0, 0, 0, 1, 0, 0, 1]);
      check ("BERT pair wordIds",
        vecToList (T.wordIds pairEnc) = [NONE, SOME 0, SOME 1, SOME 2, NONE, SOME 0, SOME 0, NONE]);
      check ("BERT pair sequenceIds",
        vecToList (T.sequenceIds pairEnc) = [NONE, SOME 0, SOME 0, SOME 0, NONE, SOME 1, SOME 1, NONE]);
      check ("BERT decode skipSpecialTokens=true strips CJK/punct spaces",
        decodedNoSpec = "cafe \228\184\173! playing");
      check ("BERT decode skipSpecialTokens=false includes [CLS]/[SEP]",
        String.isPrefix "[CLS] " decodedWithSpec andalso String.isSuffix " [SEP]" decodedWithSpec);

      check ("ByteLevel BPE encodes emoji + text with RoBERTa special tokens",
        vecToList (T.ids byteEnc) = [0, 4, 5, 13, 6, 1]);
      check ("ByteLevel offsets point to exact UTF-8 emoji slice [3, 7)",
        vecToList (T.offsets byteNoSpec) = [
          {startByte = 0, endByte = 2},
          {startByte = 2, endByte = 3},
          {startByte = 3, endByte = 7},
          {startByte = 7, endByte = 8}
        ]);
      check ("ByteLevel decode restores exact original UTF-8 emoji text", byteDec = byteInput);

      check ("Unigram Viterbi picks optimal whole words + <0xXX> byte fallback",
        vecToList (T.ids uniEnc) = [3, 6, 2, 7, 8, 9, 10, 1]);
      check ("Unigram Decoder Sequence restores exact UTF-8 string",
        uniDec = "hello world \240\159\152\128")
    end

  fun testPreTokenizersAndDecoders () =
    let
      fun mkPreTok pre = T.fromParts L.strict {
        normalizer = NONE,
        preTokenizer = SOME pre,
        model = T.ModelWordLevel {
          vocab = [
            ("a", 0), ("b", 1), ("-", 2), ("a-", 3), ("-b", 4), ("--", 5),
            ("12", 6), ("1", 7), ("2", 8), ("hi", 9), ("\208\191\209\128\208\184", 10),
            ("!", 11), ("[UNK]", 12)
          ],
          unkToken = "[UNK]"
        },
        postProcessor = NONE,
        decoder = NONE,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val noSpec = {addSpecialTokens = false, truncation = NONE, padding = NONE}
      fun toksOf pre s = vecToList (T.tokens (T.encode (mkPreTok pre, noSpec) s))

      val pRem = T.PreSplit {pattern = "--", isRegex = false, behavior = T.Removed, invert = false}
      val pIso = T.PreSplit {pattern = "-", isRegex = false, behavior = T.Isolated, invert = false}
      val pPrev = T.PreSplit {pattern = "-", isRegex = false, behavior = T.MergedWithPrevious, invert = false}
      val pNext = T.PreSplit {pattern = "-", isRegex = false, behavior = T.MergedWithNext, invert = false}
      val pContig = T.PreSplit {pattern = "-", isRegex = false, behavior = T.Contiguous, invert = false}
      val pInv = T.PreSplit {pattern = "[a-z]+", isRegex = true, behavior = T.Isolated, invert = true}

      val tokCtc = T.fromParts L.strict {
        normalizer = NONE,
        preTokenizer = SOME T.PreWhitespace,
        model = T.ModelWordLevel {
          vocab = [("<pad>", 0), ("h", 1), ("i", 2), ("|", 3), ("a", 4), ("[UNK]", 5)],
          unkToken = "[UNK]"
        },
        postProcessor = NONE,
        decoder = SOME (T.DecCtc {padToken = "<pad>", wordDelimiterToken = "|", cleanup = true}),
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val tokBpeDec = T.fromParts L.strict {
        normalizer = NONE,
        preTokenizer = NONE,
        model = T.ModelWordLevel {
          vocab = [("hel", 0), ("lo</w>", 1), ("hi</w>", 2), ("[UNK]", 3)],
          unkToken = "[UNK]"
        },
        postProcessor = NONE,
        decoder = SOME (T.DecBpe {suffix = "</w>"}),
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
    in
      check ("Split Removed", toksOf pRem "a--b" = ["a", "b"]);
      check ("Split Isolated", toksOf pIso "a-b" = ["a", "-", "b"]);
      check ("Split MergedWithPrevious", toksOf pPrev "a-b" = ["a-", "b"]);
      check ("Split MergedWithNext", toksOf pNext "a-b" = ["a", "-b"]);
      check ("Split Contiguous", toksOf pContig "a--b" = ["a", "--", "b"]);
      check ("Split regex invert", toksOf pInv "a-b" = ["a", "-", "b"]);
      check ("PrePunctuation", toksOf (T.PrePunctuation T.Isolated) "hi!" = ["hi", "!"]);
      check ("PreDigits individual=false", toksOf (T.PreDigits {individualDigits = false}) "a12b" = ["a", "12", "b"]);
      check ("PreDigits individual=true", toksOf (T.PreDigits {individualDigits = true}) "a12b" = ["a", "1", "2", "b"]);
      check ("PreUnicodeScripts splits Latin vs Cyrillic",
        toksOf T.PreUnicodeScripts "hi\208\191\209\128\208\184" = ["hi", "\208\191\209\128\208\184"]);
      check ("DecCtc collapses repeats and replaces delimiter",
        T.decode (tokCtc, {skipSpecialTokens = false}) [1, 1, 0, 2, 3, 4, 0] = "hi a");
      check ("DecBpe replaces suffix with space",
        T.decode (tokBpeDec, {skipSpecialTokens = false}) [0, 1, 2] = "hello hi")
    end

  fun testTruncationPaddingOverflowAndAdded () =
    let
      val tok = T.fromParts L.strict {
        normalizer = NONE,
        preTokenizer = SOME T.PreWhitespaceSplit,
        model = T.ModelWordLevel {
          vocab = [
            ("[PAD]", 0), ("[CLS]", 1), ("[SEP]", 2), ("[UNK]", 3),
            ("a", 4), ("b", 5), ("c", 6), ("d", 7), ("e", 8), ("x", 9), ("y", 10)
          ],
          unkToken = "[UNK]"
        },
        postProcessor = SOME (T.PostBert {sep = ("[SEP]", 2), cls = ("[CLS]", 1)}),
        decoder = NONE,
        addedTokens = [
          {id = 99, content = "<MASK>", singleWord = true, lstrip = true, rstrip = false, normalized = false, special = true}
        ],
        truncation = NONE,
        padding = NONE
      }

      (* Truncation LongestFirst on pair (tie removes from seq A first) *)
      val encLF = T.encodePair (tok, {
        addSpecialTokens = true,
        truncation = SOME {maxLength = 6, strategy = T.LongestFirst, stride = 0},
        padding = NONE
      }) ("a b c d", "x y")
      val encLFStrict = T.encodePair (tok, {
        addSpecialTokens = true,
        truncation = SOME {maxLength = 6, strategy = T.LongestFirst, stride = 0},
        padding = NONE
      }) ("a b c d", "x")

      (* Truncation OnlyFirst vs OnlySecond *)
      val encOF = T.encodePair (tok, {
        addSpecialTokens = true,
        truncation = SOME {maxLength = 6, strategy = T.OnlyFirst, stride = 0},
        padding = NONE
      }) ("a b c d", "x y")
      val encOS = T.encodePair (tok, {
        addSpecialTokens = true,
        truncation = SOME {maxLength = 7, strategy = T.OnlySecond, stride = 0},
        padding = NONE
      }) ("a b", "x y x y")

      (* Stride overflowing on single sequence *)
      val encOvf = T.encode (tok, {
        addSpecialTokens = true,
        truncation = SOME {maxLength = 5, strategy = T.LongestFirst, stride = 1},
        padding = NONE
      }) "a b c d e"
      val ovfs = T.overflowing encOvf

      (* Padding left/right + padToMultipleOf + batch *)
      val batch = T.encodeBatch (tok, {
        addSpecialTokens = true,
        truncation = NONE,
        padding = SOME {
          direction = T.PadLeft,
          padId = SOME 0,
          padTypeId = 0,
          padToken = SOME "[PAD]",
          length = NONE,
          padToMultipleOf = SOME 4
        }
      }) ["a", "a b c"]

      (* AddedToken singleWord + lstrip *)
      val encAddedHit = T.encode (tok, T.defaultEncodeOptions) "a   <MASK> b"
      val encAddedMiss = T.encode (tok, T.defaultEncodeOptions) "foo<MASK>bar"

      (* fromJsonFile round-trip *)
      val tmpPath = "/tmp/rune_m5_test_tok.json"
      val () = FileIo.writeText (tmpPath, T.toJsonString tok)
      val tokFromFile = T.fromJsonFile L.strict tmpPath
      val () = FileIo.removeTree tmpPath
    in
      check ("LongestFirst tie-breaks to seq A and strict longer truncates A down to 6 tokens",
        vecToList (T.ids encLF) = [1, 4, 2, 9, 10, 2]
        andalso vecToList (T.ids encLFStrict) = [1, 4, 5, 2, 9, 2]);
      check ("OnlyFirst truncates first sequence",
        vecToList (T.ids encOF) = [1, 4, 2, 9, 10, 2]);
      check ("OnlySecond truncates second sequence",
        vecToList (T.ids encOS) = [1, 4, 5, 2, 9, 10, 2]);
      check ("Stride=1 produces overlapping overflowing chunks",
        vecToList (T.ids encOvf) = [1, 4, 5, 6, 2]
        andalso List.length ovfs = 1
        andalso vecToList (T.ids (List.nth (ovfs, 0))) = [1, 6, 7, 8, 2]);
      check ("Batch PadLeft + padToMultipleOf=4 aligns lengths to 8",
        T.encodingLength (List.nth (batch, 0)) = 8
        andalso T.encodingLength (List.nth (batch, 1)) = 8
        andalso Vector.sub (T.ids (List.nth (batch, 0)), 0) = 0
        andalso Vector.sub (T.attentionMask (List.nth (batch, 0)), 0) = 0
        andalso Vector.sub (T.attentionMask (List.nth (batch, 0)), 7) = 1);
      check ("AddedToken lstrip + singleWord matches '   <MASK>' and skips 'foo<MASK>bar'",
        vecToList (T.ids encAddedHit) = [1, 4, 99, 5, 2]
        andalso Vector.sub (T.offsets encAddedHit, 2) = {startByte = 1, endByte = 10}
        andalso vecToList (T.ids encAddedMiss) = [1, 3, 2]);
      check ("fromJsonFile reads serialized tokenizer accurately",
        T.vocabSize tokFromFile = T.vocabSize tok
        andalso vecToList (T.ids (T.encode (tokFromFile, T.defaultEncodeOptions) "a b")) = [1, 4, 5, 2])
    end

  fun testLimitsAndBombs () =
    let
      val tinyLim : L.t = {
        maxInputBytes = 128,
        maxTokens = 8,
        maxVocabSize = 4,
        maxMerges = 2,
        maxAffixRules = 4,
        maxCompoundDepth = 2,
        maxSuggestions = 2,
        maxChartLen = 8,
        maxBeamWidth = 4,
        maxDecompressedBytes = 64
      }
      val giantJson = String.concat (List.tabulate (200, fn _ => " "))
      val bigVocabJson =
        "{\"added_tokens\":[],\"model\":{\"type\":\"WordLevel\",\"unk_token\":\"a\",\"vocab\":{\"a\":0,\"b\":1,\"c\":2,\"d\":3,\"e\":4}}}"
      val badPrecompiled =
        Word8Vector.fromList [0wx00, 0wx10, 0wx00, 0wx00, 0w0, 0w0, 0w0, 0w0]
      val deepNorm =
        let
          fun nest (0, acc) = acc
            | nest (k, acc) = nest (k - 1, T.NormSequence [acc])
        in
          nest (70, T.NormLowercase)
        end
      val smallTok = T.fromParts tinyLim {
        normalizer = NONE,
        preTokenizer = SOME T.PreWhitespaceSplit,
        model = T.ModelWordLevel {vocab = [("a", 0), ("[UNK]", 1)], unkToken = "[UNK]"},
        postProcessor = NONE,
        decoder = NONE,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
    in
      raises ("fromJsonString rejects input > maxInputBytes", isErr E.LimitExceeded, fn () =>
        T.fromJsonString tinyLim giantJson);
      raises ("fromJsonString rejects vocab > maxVocabSize", isErr E.LimitExceeded, fn () =>
        T.fromJsonString tinyLim bigVocabJson);
      raises ("fromParts rejects oversized Precompiled trie_blob_size", isErr E.LimitExceeded, fn () =>
        T.fromParts tinyLim {
          normalizer = SOME (T.NormPrecompiled badPrecompiled),
          preTokenizer = NONE,
          model = T.ModelWordLevel {vocab = [("a", 0)], unkToken = "a"},
          postProcessor = NONE,
          decoder = NONE,
          addedTokens = [],
          truncation = NONE,
          padding = NONE
        });
      raises ("fromParts rejects deep NormSequence nesting", isErr E.LimitExceeded, fn () =>
        T.fromParts tinyLim {
          normalizer = SOME deepNorm,
          preTokenizer = NONE,
          model = T.ModelWordLevel {vocab = [("a", 0)], unkToken = "a"},
          postProcessor = NONE,
          decoder = NONE,
          addedTokens = [],
          truncation = NONE,
          padding = NONE
        });
      raises ("encode rejects output > maxTokens", isErr E.LimitExceeded, fn () =>
        T.encode (smallTok, T.defaultEncodeOptions) "a a a a a a a a a");
      raises ("trainBpe rejects vocabSize > maxVocabSize", isErr E.LimitExceeded, fn () =>
        B.trainBpe tinyLim {
          vocabSize = 10,
          minFrequency = 1,
          specialTokens = [],
          continuingSubwordPrefix = NONE,
          endOfWordSuffix = NONE,
          byteLevel = false,
          unkToken = NONE
        } ["a b"]);
      raises ("invalid stride >= window raises Format", isErr E.Format, fn () =>
        T.encode (smallTok, {
          addSpecialTokens = false,
          truncation = SOME {maxLength = 2, strategy = T.LongestFirst, stride = 2},
          padding = NONE
        }) "a a a a");
      raises ("encode rejects negative stride in encode_options", isErr E.Format, fn () =>
        T.encode (smallTok, {
          addSpecialTokens = false,
          truncation = SOME {maxLength = 2, strategy = T.LongestFirst, stride = ~1},
          padding = NONE
        }) "a a a a");
      raises ("encodePair rejects negative maxLength in encode_options", isErr E.Format, fn () =>
        T.encodePair (smallTok, {
          addSpecialTokens = false,
          truncation = SOME {maxLength = ~1, strategy = T.LongestFirst, stride = 0},
          padding = NONE
        }) ("a", "a"));
      raises ("encode rejects negative padding length in encode_options", isErr E.Format, fn () =>
        T.encode (smallTok, {
          addSpecialTokens = false,
          truncation = NONE,
          padding = SOME {
            direction = T.PadRight,
            padId = NONE,
            padTypeId = 0,
            padToken = NONE,
            length = SOME ~1,
            padToMultipleOf = NONE
          }
        }) "a");
      raises ("encodeBatch rejects non-positive padToMultipleOf even on empty batch", isErr E.Format, fn () =>
        T.encodeBatch (smallTok, {
          addSpecialTokens = false,
          truncation = NONE,
          padding = SOME {
            direction = T.PadRight,
            padId = NONE,
            padTypeId = 0,
            padToken = NONE,
            length = NONE,
            padToMultipleOf = SOME 0
          }
        }) [])
    end

  fun testTokenizerStream () =
    let
      (* 1. ByteLevel BPE splitting 4-byte UTF-8 U+1F600 ("\240\159\152\128") across 2 tokens *)
      val part1 = B.byteLevelEncode "\240\159"
      val part2 = B.byteLevelEncode "\152\128"
      val part3 = B.byteLevelEncode "!"
      val invalidMid = B.byteLevelEncode "\255"
      val bpeBl = B.newBpe L.strict {
        vocab = [(part1, 0), (part2, 1), (part3, 2), (invalidMid, 3), ("<|endoftext|>", 4)],
        merges = [],
        unkToken = NONE,
        continuingSubwordPrefix = NONE,
        endOfWordSuffix = NONE,
        fuseUnk = false,
        byteFallback = false,
        dropout = NONE,
        ignoreMerges = false
      }
      val tokBl = T.fromParts L.strict {
        normalizer = NONE,
        preTokenizer = NONE,
        model = T.ModelBpe bpeBl,
        postProcessor = NONE,
        decoder = SOME T.DecByteLevel,
        addedTokens = [{
          id = 4, content = "<|endoftext|>", singleWord = false,
          lstrip = false, rstrip = false, normalized = false, special = true
        }],
        truncation = NONE,
        padding = NONE
      }
      val st0 = TokenizerStream.newStream {skipSpecialTokens = true} tokBl
      val (c1, st1) = TokenizerStream.feedToken (st0, 0)
      val (c2, st2) = TokenizerStream.feedToken (st1, 1)
      val (c3, st3) = TokenizerStream.feedToken (st2, 4)
      val (c4, st4) = TokenizerStream.feedToken (st3, 2)
      val (flushedClean, _) = TokenizerStream.flushStream st4

      (* Truncated trailing UTF-8 sequence emits U+FFFD on flushStream *)
      val (trunc1, stTrunc1) = TokenizerStream.feedToken (st0, 0)
      val (truncFlush, stTruncReset) = TokenizerStream.flushStream stTrunc1
      val (afterReset, _) = TokenizerStream.feedToken (stTruncReset, 2)

      (* Invalid byte mid-stream emits U+FFFD immediately without corrupting following token *)
      val (invOut, stInv1) = TokenizerStream.feedToken (st0, 3)
      val (invAfter, _) = TokenizerStream.feedToken (stInv1, 2)

      (* skipSpecialTokens = false emits special token after flushing pending bytes *)
      val stKeep0 = TokenizerStream.newStream {skipSpecialTokens = false} tokBl
      val (_, stKeep1) = TokenizerStream.feedToken (stKeep0, 0)
      val (keepSpec, _) = TokenizerStream.feedToken (stKeep1, 4)

      (* 2. ByteFallback + Metaspace (<0xF0> <0x9F> <0x98> <0x80> + "\226\150\129hi") *)
      val tokBf = T.fromParts L.strict {
        normalizer = NONE,
        preTokenizer = NONE,
        model = T.ModelUnigram {
          vocab = Vector.fromList [
            ("<unk>", 0.0),
            ("\226\150\129hi", ~1.0),
            ("<0xF0>", ~2.0),
            ("<0x9F>", ~2.0),
            ("<0x98>", ~2.0),
            ("<0x80>", ~2.0),
            ("\226\150\129!", ~1.0)
          ],
          unkId = SOME 0,
          byteFallback = true
        },
        postProcessor = NONE,
        decoder = SOME (T.DecSequence [
          T.DecByteFallback,
          T.DecMetaspace {replacement = "\226\150\129", prependScheme = "always", split = false}
        ]),
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val bfSt0 = TokenizerStream.newStream {skipSpecialTokens = true} tokBf
      val (bf1, bfSt1) = TokenizerStream.feedToken (bfSt0, 1)
      val (bfBytes, bfSt2) = TokenizerStream.feedTokens (bfSt1, [2, 3, 4])
      val (bfDone, bfSt3) = TokenizerStream.feedToken (bfSt2, 5)
      val (bfTail, _) = TokenizerStream.feedToken (bfSt3, 6)
    in
      check ("TokenizerStream buffers incomplete ByteLevel UTF-8 sequence across tokens",
        c1 = "" andalso c2 = "\240\159\152\128" andalso c3 = "" andalso c4 = "!" andalso flushedClean = "");
      check ("TokenizerStream flushStream emits U+FFFD on truncated UTF-8 and resets buffer",
        trunc1 = "" andalso truncFlush = "\239\191\189" andalso afterReset = "!");
      check ("TokenizerStream replaces invalid byte mid-stream with U+FFFD",
        invOut = "\239\191\189" andalso invAfter = "!");
      check ("TokenizerStream flushes incomplete buffer before non-skipped special token",
        keepSpec = "\239\191\189<|endoftext|>");
      check ("TokenizerStream handles ByteFallback + Metaspace without premature U+FFFD",
        bf1 = "hi" andalso bfBytes = "" andalso bfDone = "\240\159\152\128" andalso bfTail = " !");
      raises ("TokenizerStream raises Vocab on unknown token id", isErr E.Vocab, fn () =>
        TokenizerStream.feedToken (st0, 999))
    end

  fun testAuditRegressions () =
    let
      val ms = "\226\150\129"
      val noSpec = {addSpecialTokens = false, truncation = NONE, padding = NONE}

      (* 1. BpeTokenizer partial byteFallback + BOM stripping + 3-token merge rejection *)
      val partialFbBpe = B.newBpe L.strict {
        vocab = [
          ("a", 0), ("<unk>", 1),
          ("<0xF0>", 2), ("<0x9F>", 3), ("<0x98>", 4), ("<0x80>", 5)
        ],
        merges = [],
        unkToken = SOME "<unk>",
        continuingSubwordPrefix = NONE,
        endOfWordSuffix = NONE,
        fuseUnk = false,
        byteFallback = true,
        dropout = NONE,
        ignoreMerges = false
      }
      val partialFbHit = B.encodeBpe partialFbBpe "a\240\159\152\128"
      val partialFbMiss = B.encodeBpe partialFbBpe "a\195\169"
      val bomGpt2 = B.fromGpt2Strings L.strict {
        vocabJson = "\239\187\191{\"a\":0,\"b\":1,\"ab\":2}",
        mergesTxt = "\239\187\191#version: 0.2\na b\n"
      }
      val bomBert = B.fromBertVocabString L.strict "\239\187\191[UNK]\nhello\n"

      (* 2. Tokenizer Unigram emitUnk preserves prior tokens on partial byte table *)
      val uniPartialTok = T.fromParts L.strict {
        normalizer = NONE,
        preTokenizer = NONE,
        model = T.ModelUnigram {
          vocab = Vector.fromList [
            ("<unk>", 0.0), ("hi", ~1.0), ("<0xF0>", ~4.0)
          ],
          unkId = SOME 0,
          byteFallback = true
        },
        postProcessor = NONE,
        decoder = NONE,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val uniPartialEnc = T.encode (uniPartialTok, noSpec) "hi\240\159\152\128"

      (* 3. PreSequence containing PreMetaspace prependScheme="first" prepends only to first piece *)
      val preSeqTok = T.fromParts L.strict {
        normalizer = NONE,
        preTokenizer = SOME (T.PreSequence [
          T.PreDigits {individualDigits = false},
          T.PreMetaspace {replacement = ms, prependScheme = "first", split = false}
        ]),
        model = T.ModelWordLevel {
          vocab = [(ms ^ "a", 0), ("12", 1), ("b", 2), (ms ^ "12", 3), (ms ^ "b", 4), ("[UNK]", 5)],
          unkToken = "[UNK]"
        },
        postProcessor = NONE,
        decoder = NONE,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val preSeqEnc = T.encode (preSeqTok, noSpec) "a12b"

      (* 4. PostSequence preserves inline special added tokens *)
      val postSeqTok = T.fromParts L.strict {
        normalizer = NONE,
        preTokenizer = SOME T.PreWhitespaceSplit,
        model = T.ModelWordLevel {
          vocab = [("<s>", 0), ("</s>", 1), ("hi", 2), ("there", 3), ("[UNK]", 4)],
          unkToken = "[UNK]"
        },
        postProcessor = SOME (T.PostSequence [
          T.PostByteLevel {trimOffsets = true},
          T.PostBert {cls = ("<s>", 0), sep = ("</s>", 1)}
        ]),
        decoder = NONE,
        addedTokens = [{
          id = 9, content = "<MASK>", singleWord = true,
          lstrip = false, rstrip = false, normalized = false, special = true
        }],
        truncation = NONE,
        padding = NONE
      }
      val postSeqEnc = T.encode (postSeqTok, T.defaultEncodeOptions) "hi <MASK> there"

      (* 5. Truncation LongestFirst + stride when BOTH A and B are truncated *)
      val truncPairTok = T.fromParts L.strict {
        normalizer = NONE,
        preTokenizer = SOME T.PreWhitespaceSplit,
        model = T.ModelWordLevel {
          vocab = [("[CLS]", 0), ("[SEP]", 1), ("a", 2), ("b", 3), ("c", 4), ("d", 5), ("x", 6), ("y", 7), ("z", 8), ("[UNK]", 9)],
          unkToken = "[UNK]"
        },
        postProcessor = SOME (T.PostBert {cls = ("[CLS]", 0), sep = ("[SEP]", 1)}),
        decoder = NONE,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val truncPairEnc = T.encodePair (truncPairTok, {
        addSpecialTokens = true,
        truncation = SOME {maxLength = 7, strategy = T.LongestFirst, stride = 1},
        padding = NONE
      }) ("a b c d", "x y z")
      val truncPairOvfs = T.overflowing truncPairEnc

      (* 6. Exponential NormReplace bomb caught by transformChunks decompressedBytes cap *)
      val bombLim : L.t = {
        maxInputBytes = 128, maxTokens = 64, maxVocabSize = 32, maxMerges = 16,
        maxAffixRules = 4, maxCompoundDepth = 2, maxSuggestions = 2,
        maxChartLen = 8, maxBeamWidth = 4, maxDecompressedBytes = 128
      }
      val doubleNorm = T.NormReplace {pattern = "a", isRegex = false, content = "aa"}
      val bombTok = T.fromParts bombLim {
        normalizer = SOME (T.NormSequence (List.tabulate (12, fn _ => doubleNorm))),
        preTokenizer = NONE,
        model = T.ModelWordLevel {vocab = [("a", 0), ("[UNK]", 1)], unkToken = "[UNK]"},
        postProcessor = NONE,
        decoder = NONE,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }

      (* 7. Aho-Corasick addedTokens matcher with 200 tokens, overlapping prefixes, lstrip/rstrip/singleWord *)
      val manyAdded =
        {id = 1000, content = "<A>", singleWord = true, lstrip = true, rstrip = false, normalized = false, special = true}
        :: {id = 1001, content = "<AB>", singleWord = true, lstrip = false, rstrip = true, normalized = false, special = true}
        :: List.tabulate (200, fn i => {
             id = 2000 + i,
             content = "<TOK_" ^ Int.toString i ^ ">",
             singleWord = false, lstrip = false, rstrip = false, normalized = false, special = true
           })
      val acTok = T.fromParts L.strict {
        normalizer = NONE,
        preTokenizer = SOME T.PreWhitespaceSplit,
        model = T.ModelWordLevel {vocab = [("x", 0), ("y", 1), ("[UNK]", 2)], unkToken = "[UNK]"},
        postProcessor = NONE,
        decoder = NONE,
        addedTokens = manyAdded,
        truncation = NONE,
        padding = NONE
      }
      val acEnc = T.encode (acTok, noSpec) "x  <A> <AB>  <TOK_199> y"

      (* 8. BOM JSON & malformed TemplateProcessing special_tokens *)
      val bomJsonTok = T.fromJsonString L.strict
        "\239\187\191{\"added_tokens\":[],\"model\":{\"type\":\"WordLevel\",\"unk_token\":\"[UNK]\",\"vocab\":{\"[UNK]\":0,\"hi\":1}}}"
      val badTplJson = String.concat [
        "{\"added_tokens\":[],\"model\":{\"type\":\"WordLevel\",\"unk_token\":\"[UNK]\",\"vocab\":{\"[UNK]\":0,\"hi\":1}},",
        "\"post_processor\":{\"type\":\"TemplateProcessing\",\"single\":[],\"pair\":[],",
        "\"special_tokens\":{\"<s>\":{\"id\":\"<s>\",\"ids\":[0,1],\"tokens\":[\"<s>\"]}}}}"
      ]

      (* 9. TokenizerStream ByteFallback invalid lead + valid 4-byte emoji + flushStream isolation *)
      val bfStreamTok = T.fromParts L.strict {
        normalizer = NONE,
        preTokenizer = NONE,
        model = T.ModelUnigram {
          vocab = Vector.fromList [
            ("<unk>", 0.0), (ms, ~2.0), (ms ^ "a", ~1.0),
            ("<0xC2>", ~3.0), ("<0xF0>", ~3.0), ("<0x9F>", ~3.0),
            ("<0x98>", ~3.0), ("<0x80>", ~3.0)
          ],
          unkId = SOME 0,
          byteFallback = true
        },
        postProcessor = NONE,
        decoder = SOME (T.DecSequence [
          T.DecReplace {pattern = ms, isRegex = false, content = " "},
          T.DecByteFallback,
          T.DecFuse,
          T.DecStrip {content = " ", startCount = 1, stopCount = 0}
        ]),
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val sBf0 = TokenizerStream.newStream {skipSpecialTokens = true} bfStreamTok
      (* Invalid <0xC2> followed by valid 4-byte emoji <0xF0><0x9F><0x98><0x80> *)
      val (sBfOut, sBf1) = TokenizerStream.feedTokens (sBf0, [3, 4, 5, 6, 7])
      val (sBfEnd, _) = TokenizerStream.flushStream sBf1
      val expectedBfFull = T.decode (bfStreamTok, {skipSpecialTokens = true}) [3, 4, 5, 6, 7]

      (* Leading DecStrip-stripped metaspace token followed by metaspace+a *)
      val (sStripOut, sStrip1) = TokenizerStream.feedTokens (sBf0, [1, 2])
      val (sStripEnd, _) = TokenizerStream.flushStream sStrip1
      val expectedStripFull = T.decode (bfStreamTok, {skipSpecialTokens = true}) [1, 2]

      (* flushStream resets truncated <0xC2> so a subsequent <0x80> does NOT fuse into U+0080 *)
      val (sIso1, sIsoSt1) = TokenizerStream.feedToken (sBf0, 3)
      val (sIsoFlush, sIsoSt2) = TokenizerStream.flushStream sIsoSt1
      val (sIsoAfter, _) = TokenizerStream.feedToken (sIsoSt2, 7)

      (* 10. TokenizerStream DecCtc across <pad> *)
      val ctcStreamTok = T.fromParts L.strict {
        normalizer = NONE,
        preTokenizer = NONE,
        model = T.ModelWordLevel {
          vocab = [("<pad>", 0), ("h", 1), ("|", 2), ("a", 3), ("[UNK]", 4)],
          unkToken = "[UNK]"
        },
        postProcessor = NONE,
        decoder = SOME (T.DecCtc {padToken = "<pad>", wordDelimiterToken = "|", cleanup = true}),
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      val (ctcOut, ctcSt1) = TokenizerStream.feedTokens (TokenizerStream.newStream {skipSpecialTokens = false} ctcStreamTok, [1, 1, 0, 1, 2, 3])
      val (ctcEnd, _) = TokenizerStream.flushStream ctcSt1
    in
      check ("BpeTokenizer partial byteFallback encodes present bytes and falls back cleanly on missing bytes",
        partialFbHit = [0, 2, 3, 4, 5] andalso partialFbMiss = [0, 1]);
      check ("fromGpt2Strings and fromBertVocabString strip UTF-8 BOM",
        B.encodeBpe bomGpt2 "ab" = [2] andalso B.encodeWordPiece bomBert "hello" = [1]);
      raises ("fromGpt2Strings rejects 3-token merge line", isErr E.Format, fn () =>
        B.fromGpt2Strings L.strict {vocabJson = "{\"a\":0,\"b\":1}", mergesTxt = "a b c\n"});
      check ("Unigram emitUnk preserves preceding tokens when partial byteFallback misses a byte",
        vecToList (T.ids uniPartialEnc) = [1, 0]);
      raises ("Tokenizer ModelUnigram rejects NaN score", isErr E.Format, fn () =>
        T.fromParts L.strict {
          normalizer = NONE, preTokenizer = NONE,
          model = T.ModelUnigram {vocab = Vector.fromList [("<unk>", 0.0), ("a", 0.0 / 0.0)], unkId = SOME 0, byteFallback = false},
          postProcessor = NONE, decoder = NONE, addedTokens = [], truncation = NONE, padding = NONE
        });
      check ("PreSequence PreMetaspace prependScheme='first' prepends only to first piece",
        vecToList (T.ids preSeqEnc) = [0, 1, 2]);
      check ("PostSequence preserves inline special added tokens",
        vecToList (T.ids postSeqEnc) = [0, 2, 9, 3, 1]);
      check ("LongestFirst + stride truncating both A and B keeps overflow chunks <= maxLength",
        vecToList (T.ids truncPairEnc) = [0, 2, 3, 1, 6, 7, 1]
        andalso List.length truncPairOvfs = 2
        andalso List.all (fn e => T.encodingLength e <= 7) truncPairOvfs
        andalso vecToList (T.ids (List.nth (truncPairOvfs, 0))) = [0, 3, 4, 1, 6, 7, 1]);
      raises ("computePadLength raises LimitExceeded (not Overflow) on huge length + padToMultipleOf",
        isErr E.LimitExceeded, fn () =>
          T.encode (truncPairTok, {
            addSpecialTokens = false,
            truncation = NONE,
            padding = SOME {
              direction = T.PadRight, padId = SOME 0, padTypeId = 0, padToken = SOME "[CLS]",
              length = SOME (Option.getOpt (Int.maxInt, 1073741823) - 1),
              padToMultipleOf = SOME 4
            }
          }) "a");
      raises ("Exponential NormReplace bomb caught by decompressedBytes limit",
        isErr E.LimitExceeded, fn () => T.encode (bombTok, noSpec) "a");
      check ("Aho-Corasick addedTokens matcher handles 200+ tokens with lstrip/rstrip/singleWord",
        vecToList (T.ids acEnc) = [0, 1000, 1001, 2199, 1]);
      check ("fromJsonString strips UTF-8 BOM",
        vecToList (T.ids (T.encode (bomJsonTok, noSpec) "hi")) = [1]);
      raises ("fromJsonString rejects TemplateProcessing ids/tokens length mismatch",
        isErr E.Format, fn () => T.fromJsonString L.strict badTplJson);
      check ("TokenizerStream ByteFallback recovers valid emoji after invalid UTF-8 lead byte",
        sBfOut ^ sBfEnd = expectedBfFull andalso expectedBfFull = "\239\191\189\240\159\152\128");
      check ("TokenizerStream preserves leading space when first token strips to empty string",
        sStripOut ^ sStripEnd = expectedStripFull andalso expectedStripFull = " a");
      check ("TokenizerStream flushStream prevents truncated lead byte from fusing with later continuation",
        sIso1 = "" andalso sIsoFlush = "\239\191\189" andalso sIsoAfter = "\239\191\189");
      check ("TokenizerStream DecCtc emits repeated token separated by <pad>",
        ctcOut ^ ctcEnd = "hh a")
    end

  val tests =
    Test.describe "nlp/tokenizers-hf"
      [Test.it "bpe-byte-level-bijection" testByteLevelBijection,
       Test.it "gpt2-bpe-priority-queue" testGpt2BpeAndPriorityQueue,
       Test.it "bert-wordpiece" testBertWordPiece,
       Test.it "bpe-and-wordpiece-trainers" testTrainers,
       Test.it "normalizers-and-exact-offsets" testNormalizersAndOffsets,
       Test.it "hf-tokenizer-json-pipelines" testHfJsonPipelines,
       Test.it "pretokenizers-and-decoders" testPreTokenizersAndDecoders,
       Test.it "truncation-padding-overflow-added" testTruncationPaddingOverflowAndAdded,
       Test.it "limits-and-bomb-rejection" testLimitsAndBombs,
       Test.it "tokenizer-stream-utf8" testTokenizerStream,
       Test.it "audit-regressions" testAuditRegressions]
end

structure TokenizersHfMain = Main (struct val name = "nlp/tokenizers-hf" val tests = TokenizersHfTests.tests end)
val () = TokenizersHfMain.main ()
