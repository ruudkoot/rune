(* libraries: test/unit collections unicode binary regex nlp nlp/tokenizers *)
(* Unit tests for SentencePiece and Tiktoken (M6). *)
structure SentencePieceTiktokenTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = NlpError
  structure L = NlpLimits
  structure SP = SentencePiece
  structure TK = Tiktoken
  structure T = Tokenizer

  fun isErr cat (E.Error {category = c, ...}) = c = cat
    | isErr _ _ = false

  fun vecToList v = Vector.foldr op:: [] v

  (* Helper: build a SentencePiece ModelProto protobuf directly for testing *)
  fun buildSyntheticModelProto
      {pieces : (string * real * int) list,
       modelType : int,
       vocabSize : int,
       byteFallback : bool,
       unkId : int,
       bosId : int,
       eosId : int,
       padId : int,
       normName : string,
       charmap : Word8Vector.vector,
       addDummyPrefix : bool,
       removeExtraWs : bool,
       escapeWs : bool} : Word8Vector.vector =
    let
      val buf = ByteBuf.new 512
      fun pushTag (f, w) = Leb128.pushUnsigned (buf, IntInf.fromInt (f * 8 + w))
      fun pushSubTag (b, f, w) = Leb128.pushUnsigned (b, IntInf.fromInt (f * 8 + w))
      fun pushVarintU (b, n) =
        if n >= 0 then Leb128.pushUnsigned (b, IntInf.fromInt n)
        else Leb128.pushUnsigned (b, Word64.toLargeInt (Word64.fromLargeInt (IntInf.fromInt n)))
      fun pushStr (b, f, s) =
        (pushSubTag (b, f, 2);
         Leb128.pushUnsigned (b, IntInf.fromInt (String.size s));
         ByteBuf.pushString (b, s))
      fun pushBytes (b, f, v) =
        (pushSubTag (b, f, 2);
         Leb128.pushUnsigned (b, IntInf.fromInt (Word8Vector.length v));
         ByteBuf.pushBytes (b, v))

      val () =
        List.app (fn (p, sc, pt) =>
          let val pb = ByteBuf.new 32
          in
            pushStr (pb, 1, p);
            pushSubTag (pb, 2, 5);
            ByteBuf.pushF32LE (pb, sc);
            if pt <> 1 then (pushSubTag (pb, 3, 0); pushVarintU (pb, pt)) else ();
            pushBytes (buf, 1, ByteBuf.toVector pb)
          end) pieces

      val tb = ByteBuf.new 64
      val () =
        (pushSubTag (tb, 3, 0); pushVarintU (tb, modelType);
         pushSubTag (tb, 4, 0); pushVarintU (tb, vocabSize);
         pushSubTag (tb, 35, 0); ByteBuf.pushIntByte (tb, if byteFallback then 1 else 0);
         pushSubTag (tb, 40, 0); pushVarintU (tb, unkId);
         pushSubTag (tb, 41, 0); pushVarintU (tb, bosId);
         pushSubTag (tb, 42, 0); pushVarintU (tb, eosId);
         pushSubTag (tb, 43, 0); pushVarintU (tb, padId);
         pushStr (tb, 45, "<unk>");
         pushStr (tb, 46, "<s>");
         pushStr (tb, 47, "</s>");
         pushStr (tb, 48, "<pad>"))
      val () = pushBytes (buf, 2, ByteBuf.toVector tb)

      val nb = ByteBuf.new 64
      val () =
        (pushStr (nb, 1, normName);
         if Word8Vector.length charmap > 0 then pushBytes (nb, 2, charmap) else ();
         pushSubTag (nb, 3, 0); ByteBuf.pushIntByte (nb, if addDummyPrefix then 1 else 0);
         pushSubTag (nb, 4, 0); ByteBuf.pushIntByte (nb, if removeExtraWs then 1 else 0);
         pushSubTag (nb, 5, 0); ByteBuf.pushIntByte (nb, if escapeWs then 1 else 0))
      val () = pushBytes (buf, 3, ByteBuf.toVector nb)
      (* Also attach a denormalizer_spec (field 5) *)
      val () = pushBytes (buf, 5, ByteBuf.toVector nb)
      val _ = pushTag
    in
      ByteBuf.toVector buf
    end

  fun buildSyntheticCharmapAtoTilde () : Word8Vector.vector =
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

  fun buildCyclicCharmapBomb () : Word8Vector.vector =
    (* Craft a cyclic Darts-clone double-array trie:
       root initPos = 1
       from node 1 on byte 'a' (0x61 = 97): nextPos = 1 ^ 97 = 96
         units[96]: label=97, offset=(96 ^ 2) = 98 -> unit = (98 << 10) | 97 => nextNode = 2
       from node 2 on byte 'b' (0x62 = 98): nextPos = 2 ^ 98 = 96? Wait: 2 ^ 98 = 96, collision!
       Pick node 1 -> 'a' (97): nextPos = 1 ^ 97 = 96; nextNode = 1 (self-loop!) -> offset = 96 ^ 1 = 97!
       units[96] = (97 << 10) | 97:
       nextNode = 96 ^ 97 = 1 == initPos! Cycle 1 -> 1! *)
    let
      val numUnits = 128
      val units = Array.array (numUnits, 0wxFFFFFFFF : Word32.word)
      val () = Array.update (units, 0, 0wx400) (* initPos = 1 *)
      val () = Array.update (units, 96, Word32.orb (Word32.<< (0w97, 0w10), 0w97))
      val bytes = Word8Array.array (4 + numUnits * 4 + 4, 0w0 : Word8.word)
      fun putU32 (off, w) =
        (Word8Array.update (bytes, off, Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF))));
         Word8Array.update (bytes, off + 1, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))));
         Word8Array.update (bytes, off + 2, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))));
         Word8Array.update (bytes, off + 3, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF)))))
      val () = putU32 (0, Word32.fromInt (numUnits * 4))
      val () = Array.appi (fn (i, w) => putU32 (4 + i * 4, w)) units
    in
      Word8Array.vector bytes
    end

  fun testSentencePieceProtobufAndViterbi () =
    let
      val ms = "\226\150\129"
      val charmap = buildSyntheticCharmapAtoTilde ()
      val pieces = [
        ("<unk>", 0.0, 2),
        ("<s>", 0.0, 3),
        ("</s>", 0.0, 3),
        (ms, ~5.0, 1),
        (ms ^ "hello", ~1.0, 1),
        (ms ^ "he", ~2.2, 1),
        ("llo", ~2.3, 1),
        (ms ^ "tilde", ~1.1, 1),
        ("h", ~6.0, 1),
        ("e", ~6.0, 1),
        ("l", ~6.0, 1),
        ("o", ~6.0, 1),
        ("t", ~6.0, 1),
        ("i", ~6.0, 1),
        ("d", ~6.0, 1),
        ("<0xF0>", ~4.0, 6),
        ("<0x9F>", ~4.0, 6),
        ("<0x98>", ~4.0, 6),
        ("<0x80>", ~4.0, 6)
      ]
      val rawProto = buildSyntheticModelProto {
        pieces = pieces,
        modelType = 1,
        vocabSize = List.length pieces,
        byteFallback = true,
        unkId = 0,
        bosId = 1,
        eosId = 2,
        padId = ~1,
        normName = "nmt_nfkc",
        charmap = charmap,
        addDummyPrefix = true,
        removeExtraWs = true,
        escapeWs = true
      }
      val sp = SP.fromModelBytes L.strict rawProto
      val rtBytes = SP.toModelBytes sp
      val spRt = SP.fromModelBytes L.strict rtBytes

      (* Write & read via fromModelFile *)
      val tmpPath = "/tmp/rune_m6_test_sp.model"
      val os = BinIO.openOut tmpPath
      val () = (BinIO.output (os, rtBytes); BinIO.closeOut os)
      val spFile = SP.fromModelFile L.strict tmpPath
      val () = OS.FileSys.remove tmpPath

      val ids = SP.encodeIds spFile "  hello   A  \240\159\152\128 "
      val pcs = SP.encodePieces spFile "  hello   A  \240\159\152\128 "
      val decoded = SP.decodeIds spFile ids

      (* Subword regularization: FFBS (nbestSize <= 0) & A* N-best (nbestSize > 1) *)
      val s1Best = SP.encodeSample spFile {nbestSize = 1, alpha = 0.5, seed = 0w1} "hello"
      val ffbsA1 = SP.encodeSample spFile {nbestSize = ~1, alpha = 0.2, seed = 0w42} "hello"
      val ffbsA2 = SP.encodeSample spFile {nbestSize = ~1, alpha = 0.2, seed = 0w42} "hello"
      val ffbsSawAlt =
        let
          fun findDiff k =
            if k > 40 then false
            else
              let val sample = SP.encodeSample spFile {nbestSize = ~1, alpha = 0.1, seed = Word64.fromInt k} "hello"
              in
                if sample <> s1Best andalso SP.decodeIds spFile sample = "hello" then true
                else findDiff (k + 1)
              end
        in
          findDiff 1
        end
      val astarA = SP.encodeSample spFile {nbestSize = 5, alpha = 0.2, seed = 0w77} "hello"
      val astarB = SP.encodeSample spFile {nbestSize = 5, alpha = 0.2, seed = 0w77} "hello"
      val astarSawAlt =
        let
          fun findDiff k =
            if k > 40 then false
            else
              let val sample = SP.encodeSample spFile {nbestSize = 5, alpha = 0.05, seed = Word64.fromInt k} "hello"
              in
                if sample <> s1Best andalso SP.decodeIds spFile sample = "hello" then true
                else findDiff (k + 1)
              end
        in
          findDiff 1
        end

      (* toTokenizer integration *)
      val tok = SP.toTokenizer spFile
      val encTok = T.encode (tok, {addSpecialTokens = false, truncation = NONE, padding = NONE}) "hello A"
      val decTok = T.decode (tok, {skipSpecialTokens = true}) (vecToList (T.ids encTok))
    in
      check ("SentencePiece modelType = Unigram", SP.modelType spRt = SP.Unigram);
      check ("SentencePiece vocabSize preserved across round-trip",
        SP.vocabSize sp = 19 andalso SP.vocabSize spRt = 19 andalso SP.vocabSize spFile = 19);
      check ("pieceToId / idToPiece",
        SP.pieceToId (spRt, ms ^ "hello") = SOME 4
        andalso SP.idToPiece (spRt, 7) = SOME (ms ^ "tilde"));
      check ("Viterbi + precompiled charmap + byte fallback",
        vecToList ids = [4, 7, 3, 15, 16, 17, 18]
        andalso vecToList pcs = [ms ^ "hello", ms ^ "tilde", ms, "<0xF0>", "<0x9F>", "<0x98>", "<0x80>"]);
      check ("decodeIds restores UTF-8 emoji and charmap output",
        decoded = "hello tilde \240\159\152\128");
      check ("encodeSample nbestSize=1 matches Viterbi 1-best", s1Best = SP.encodeIds spFile "hello");
      check ("FFBS sampling is deterministic per seed and explores alternatives",
        ffbsA1 = ffbsA2 andalso SP.decodeIds spFile ffbsA1 = "hello" andalso ffbsSawAlt);
      check ("A* N-best sampling is deterministic per seed and explores alternatives",
        astarA = astarB andalso SP.decodeIds spFile astarA = "hello" andalso astarSawAlt);
      check ("toTokenizer matches SentencePiece encoding and decoding",
        T.vocabSize tok = 19
        andalso vecToList (T.ids encTok) = vecToList (SP.encodeIds spFile "hello A")
        andalso decTok = "hello tilde")
    end

  fun testSentencePieceOtherModelTypes () =
    let
      val ms = "\226\150\129"
      val empty = Word8Vector.fromList []
      (* BPE SentencePiece model *)
      val bpePieces = [
        ("<unk>", 0.0, 2),
        (ms, ~3.0, 1),
        ("h", ~3.0, 1),
        ("i", ~3.0, 1),
        ("!", ~3.0, 1),
        (ms ^ "h", ~0.5, 1),
        (ms ^ "hi", ~1.0, 1)
      ]
      val bpeBytes = buildSyntheticModelProto {
        pieces = bpePieces,
        modelType = 2,
        vocabSize = 7,
        byteFallback = false,
        unkId = 0,
        bosId = ~1,
        eosId = ~1,
        padId = ~1,
        normName = "identity",
        charmap = empty,
        addDummyPrefix = true,
        removeExtraWs = true,
        escapeWs = true
      }
      val spBpe = SP.fromModelBytes L.strict bpeBytes

      (* Word SentencePiece model *)
      val wordPieces = [
        ("<unk>", 0.0, 2),
        (ms ^ "cat", 0.0, 1),
        (ms ^ "dog", 0.0, 1)
      ]
      val wordBytes = buildSyntheticModelProto {
        pieces = wordPieces,
        modelType = 3,
        vocabSize = 3,
        byteFallback = false,
        unkId = 0,
        bosId = ~1,
        eosId = ~1,
        padId = ~1,
        normName = "identity",
        charmap = empty,
        addDummyPrefix = true,
        removeExtraWs = true,
        escapeWs = true
      }
      val spWord = SP.fromModelBytes L.strict wordBytes

      (* Char SentencePiece model *)
      val charPieces = [
        ("<unk>", 0.0, 2),
        (ms, 0.0, 1),
        ("a", 0.0, 1),
        ("b", 0.0, 1)
      ]
      val charBytes = buildSyntheticModelProto {
        pieces = charPieces,
        modelType = 4,
        vocabSize = 4,
        byteFallback = false,
        unkId = 0,
        bosId = ~1,
        eosId = ~1,
        padId = ~1,
        normName = "identity",
        charmap = empty,
        addDummyPrefix = true,
        removeExtraWs = true,
        escapeWs = true
      }
      val spChar = SP.fromModelBytes L.strict charBytes
    in
      check ("SentencePiece BPE model encodes and decodes",
        SP.modelType spBpe = SP.Bpe
        andalso vecToList (SP.encodeIds spBpe "hi!") = [6, 4]
        andalso SP.decodeIds spBpe (SP.encodeIds spBpe "hi!") = "hi!");
      check ("SentencePiece Word model encodes known & unknown words",
        SP.modelType spWord = SP.Word
        andalso vecToList (SP.encodeIds spWord "cat bird dog") = [1, 0, 2]);
      check ("SentencePiece Char model encodes scalar-by-scalar",
        SP.modelType spChar = SP.Char
        andalso vecToList (SP.encodeIds spChar "ab") = [1, 2, 3]
        andalso SP.decodeIds spChar (SP.encodeIds spChar "ab") = "ab")
    end

  fun testSentencePieceUnigramTrainer () =
    let
      val corpus = [
        "low low low low low",
        "lower lower lower",
        "newest newest newest newest newest newest",
        "widest widest widest widest",
        "hello world hello world"
      ]
      val sp = SP.trainUnigram {
        vocabSize = 36,
        seedMultiplier = 4,
        shrinkingFactor = 0.75,
        numSubIterations = 2,
        characterCoverage = 1.0,
        unkToken = "<unk>",
        specialTokens = ["<s>", "</s>"]
      } corpus
      val rt = SP.fromModelBytes L.strict (SP.toModelBytes sp)
      val idsNewest = SP.encodeIds rt "newest"
      val idsHello = SP.encodeIds rt "hello world"
      val tok = SP.toTokenizer rt
      val tokEnc = T.encode (tok, {addSpecialTokens = false, truncation = NONE, padding = NONE}) "newest"
    in
      check ("trainUnigram respects vocabSize cap",
        SP.vocabSize sp <= 36 andalso SP.modelType sp = SP.Unigram);
      check ("trainUnigram learns multi-char subwords for frequent words",
        Vector.length idsNewest <= 3 andalso Vector.length idsHello <= 5);
      check ("trainUnigram round-trips via encode/decode and protobuf",
        SP.decodeIds rt idsNewest = "newest"
        andalso SP.decodeIds rt idsHello = "hello world");
      check ("trainUnigram toTokenizer agrees on decode",
        T.decode (tok, {skipSpecialTokens = true}) (vecToList (T.ids tokEnc)) = "newest");
      raises ("trainUnigram rejects non-positive vocabSize", isErr E.Format, fn () =>
        SP.trainUnigram {
          vocabSize = 0, seedMultiplier = 2, shrinkingFactor = 0.75,
          numSubIterations = 2, characterCoverage = 1.0, unkToken = "<unk>", specialTokens = []
        } corpus);
      raises ("trainUnigram rejects invalid shrinkingFactor", isErr E.Format, fn () =>
        SP.trainUnigram {
          vocabSize = 10, seedMultiplier = 2, shrinkingFactor = 1.0,
          numSubIterations = 2, characterCoverage = 1.0, unkToken = "<unk>", specialTokens = []
        } corpus)
    end

  fun testSentencePieceBombs () =
    let
      val tinyLim : L.t = {
        maxInputBytes = 1024,
        maxTokens = 16,
        maxVocabSize = 8,
        maxMerges = 4,
        maxAffixRules = 4,
        maxCompoundDepth = 2,
        maxSuggestions = 2,
        maxChartLen = 8,
        maxBeamWidth = 4,
        maxDecompressedBytes = 128
      }
      (* 12-byte overlong varint bomb: 0x08 (field 1 varint), then 11 x 0x80, 0x01 *)
      val overlongVarint =
        Word8Vector.fromList (0wx08 :: List.tabulate (11, fn _ => 0wx80) @ [0wx01])
      (* Unsupported wire type 3 *)
      val badWire = Word8Vector.fromList [0wx0B]
      (* Field 0 tag *)
      val fieldZero = Word8Vector.fromList [0wx00]
      (* Length bomb claiming 1,000,000 bytes on field 1 *)
      val lenBomb = Word8Vector.fromList [0wx0A, 0wxC0, 0wx84, 0wx3D]
      (* Cyclic precompiled_charsmap inside valid ModelProto *)
      val cyclicProto = buildSyntheticModelProto {
        pieces = [("<unk>", 0.0, 2)],
        modelType = 1,
        vocabSize = 1,
        byteFallback = false,
        unkId = 0,
        bosId = ~1,
        eosId = ~1,
        padId = ~1,
        normName = "nmt_nfkc",
        charmap = buildCyclicCharmapBomb (),
        addDummyPrefix = true,
        removeExtraWs = true,
        escapeWs = true
      }
      (* Out-of-bounds pool offset in precompiled_charsmap *)
      val badPoolUnits = Array.array (67, 0wxFFFFFFFF : Word32.word)
      val () = Array.update (badPoolUnits, 0, 0wx400)
      val () = Array.update (badPoolUnits, 64, 0wx941)
      val () = Array.update (badPoolUnits, 66, 0wx80000099)
      val badPoolBytes = Word8Array.array (4 + 67 * 4 + 2, 0w0 : Word8.word)
      fun putU32Arr (arr, off, w) =
        (Word8Array.update (arr, off, Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF))));
         Word8Array.update (arr, off + 1, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))));
         Word8Array.update (arr, off + 2, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))));
         Word8Array.update (arr, off + 3, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF)))))
      val () = putU32Arr (badPoolBytes, 0, Word32.fromInt (67 * 4))
      val () = Array.appi (fn (i, w) => putU32Arr (badPoolBytes, 4 + i * 4, w)) badPoolUnits
      val badPoolProto = buildSyntheticModelProto {
        pieces = [("<unk>", 0.0, 2)],
        modelType = 1,
        vocabSize = 1,
        byteFallback = false,
        unkId = 0,
        bosId = ~1,
        eosId = ~1,
        padId = ~1,
        normName = "nmt_nfkc",
        charmap = Word8Array.vector badPoolBytes,
        addDummyPrefix = true,
        removeExtraWs = true,
        escapeWs = true
      }
      (* Too many pieces > tinyLim.maxVocabSize (8) *)
      val tooManyPieces = buildSyntheticModelProto {
        pieces = List.tabulate (10, fn i => ("p" ^ Int.toString i, 0.0, 1)),
        modelType = 1,
        vocabSize = 10,
        byteFallback = false,
        unkId = 0,
        bosId = ~1,
        eosId = ~1,
        padId = ~1,
        normName = "nmt_nfkc",
        charmap = Word8Vector.fromList [],
        addDummyPrefix = true,
        removeExtraWs = true,
        escapeWs = true
      }
    in
      raises ("rejects empty protobuf bytes", isErr E.Format, fn () =>
        SP.fromModelBytes tinyLim (Word8Vector.fromList []));
      raises ("rejects >10-byte overlong varint", isErr E.Format, fn () =>
        SP.fromModelBytes tinyLim overlongVarint);
      raises ("rejects unsupported protobuf wire type", isErr E.Format, fn () =>
        SP.fromModelBytes tinyLim badWire);
      raises ("rejects protobuf field 0", isErr E.Format, fn () =>
        SP.fromModelBytes tinyLim fieldZero);
      raises ("rejects length-delimited bomb > maxDecompressedBytes", isErr E.LimitExceeded, fn () =>
        SP.fromModelBytes tinyLim lenBomb);
      raises ("rejects cyclic precompiled_charsmap double-array trie", isErr E.Format, fn () =>
        SP.fromModelBytes L.strict cyclicProto);
      raises ("rejects out-of-bounds pool offset in precompiled_charsmap", isErr E.Format, fn () =>
        SP.fromModelBytes L.strict badPoolProto);
      raises ("rejects vocabSize > maxVocabSize", isErr E.LimitExceeded, fn () =>
        SP.fromModelBytes tinyLim tooManyPieces)
    end

  fun buildFull256RankString (extraTokens : string list) : string =
    let
      val buf = CharBuf.new 4096
      fun addByte b =
        let val v = Word8Vector.fromList [Word8.fromInt b]
        in
          CharBuf.pushString (buf, Base64.encode v);
          CharBuf.pushChar (buf, #" ");
          CharBuf.pushString (buf, Int.toString b);
          CharBuf.pushChar (buf, #"\n")
        end
      fun loopB b = if b >= 256 then () else (addByte b; loopB (b + 1))
      val () = loopB 0
      fun loopExtra ([], _) = ()
        | loopExtra (tok :: rest, r) =
            (CharBuf.pushString (buf, Base64.encodeString tok);
             CharBuf.pushChar (buf, #" ");
             CharBuf.pushString (buf, Int.toString r);
             CharBuf.pushChar (buf, #"\n");
             loopExtra (rest, r + 1))
      val () = loopExtra (extraTokens, 256)
    in
      CharBuf.toString buf
    end

  fun testTiktokenPresetsAndBpe () =
    let
      val extras = [
        "ab", "abab", "Hello", "World", " world", " I", "'VE", "'t", " don",
        "123", "45", "12", "  ", "   ", "\r\n", "\240\159\152\128"
      ]
      val rankStr = buildFull256RankString extras
      val allPresets = [
        TK.R50kBase, TK.P50kBase, TK.P50kEdit,
        TK.Cl100kBase, TK.O200kBase, TK.Llama3, TK.Qwen2
      ]

      (* Verify all 7 presets compile, encode/decode, and match expected regex splits *)
      val presetRoundTripsOk =
        List.all (fn p =>
          let
            val tk = TK.fromRankString {
              limits = L.strict,
              pattern = TK.presetPattern p,
              specialTokens = TK.presetSpecialTokens p
            } rankStr
            val sample = "HelloWorld, don't I'VE 12345   \240\159\152\128\n"
            val ids = TK.encode tk sample
            val dec = TK.decode tk ids
            val offs = TK.encodeWithOffsets tk sample
            val joined =
              String.concat (Vector.foldr (fn ((_, sp), acc) => NlpSpan.slice (sample, sp) :: acc) [] offs)
          in
            dec = sample andalso joined = sample
          end) allPresets

      (* Check distinct preset regex splitting behaviors *)
      fun pieceStrings p s =
        let
          val tk = TK.fromRankString {
            limits = L.strict,
            pattern = TK.presetPattern p,
            specialTokens = TK.presetSpecialTokens p
          } (buildFull256RankString [])
          (* With only 256 single-byte ranks, regex split spans are visible by grouping consecutive byte spans?
             Better: test directly via Regex.findAll with Tiktoken.presetPattern p! *)
          val re = Regex.compile {dialect = Regex.PcreLite, flags = Regex.defaultFlags, maxSteps = SOME 100000}
            (TK.presetPattern p)
          val ms = Regex.findAll (re, s)
          val _ = tk
        in
          List.map (fn m => String.substring (s, #start (#whole m), #length (#whole m))) ms
        end

      (* Test special tokens & encodeOrdinary & toRankString & fromPresetFile *)
      val tkEdit = TK.fromRankString {
        limits = L.strict,
        pattern = TK.presetPattern TK.P50kEdit,
        specialTokens = TK.presetSpecialTokens TK.P50kEdit
      } rankStr
      val specInput = "<|fim_prefix|>Hello<|fim_middle|> world<|endoftext|>"
      val specWithOff = TK.encodeWithOffsets tkEdit specInput
      val specIds = TK.encode tkEdit specInput
      val ordIds = TK.encodeOrdinary tkEdit specInput

      val tmpPath = "/tmp/rune_m6_test.tiktoken"
      val () =
        let val os = TextIO.openOut tmpPath
        in TextIO.output (os, TK.toRankString tkEdit); TextIO.closeOut os end
      val tkFile = TK.fromPresetFile {limits = L.strict, preset = TK.P50kEdit, path = tmpPath}
      val () = OS.FileSys.remove tmpPath

      (* Test O(n log n) PQ BPE on 2000-byte unbroken string *)
      val tkLong = TK.fromRankString {
        limits = L.defaults,
        pattern = TK.presetPattern TK.Cl100kBase,
        specialTokens = []
      } rankStr
      val longStr = String.concat (List.tabulate (500, fn _ => "abab"))
      val longIds = TK.encode tkLong longStr
      val ababId = 256 + 1

      (* Test invalid UTF-8 decodeBytes vs decode *)
      val rawBytes = TK.decodeBytes tkEdit (Vector.fromList [0xFF, 0x41])
      val replStr = TK.decode tkEdit (Vector.fromList [0xFF, 0x41])
    in
      check ("All 7 Tiktoken presets round-trip UTF-8 + offsets", presetRoundTripsOk);
      check ("R50kBase splits contractions and trailing space",
        pieceStrings TK.R50kBase "don't a  " = ["don", "'t", " a", "  "]);
      check ("Cl100kBase splits 1-3 digit numbers & case-insensitive contractions",
        pieceStrings TK.Cl100kBase "I'VE 12345" = ["I", "'VE", " 123", "45"]
        orelse pieceStrings TK.Cl100kBase "I'VE 12345" = ["I", "'VE", " ", "123", "45"]);
      check ("O200kBase splits CamelCase words",
        pieceStrings TK.O200kBase "HelloWorld" = ["Hello", "World"]);
      check ("Qwen2 splits single digits",
        pieceStrings TK.Qwen2 "123" = ["1", "2", "3"]);
      check ("Llama3 splits 1-3 digits",
        pieceStrings TK.Llama3 "1234" = ["123", "4"]);
      check ("Special tokens emitted with exact IDs and offsets",
        vecToList specIds = [50279, 258, 50280, 260, 50256]
        andalso #2 (Vector.sub (specWithOff, 0)) = {startByte = 0, endByte = 14}
        andalso #2 (Vector.sub (specWithOff, 4)) = {startByte = 39, endByte = 52});
      check ("encodeOrdinary treats special token strings as ordinary bytes",
        Vector.length ordIds > Vector.length specIds
        andalso TK.decode tkEdit ordIds = specInput);
      check ("fromPresetFile + toRankString round-trips exactly",
        TK.vocabSize tkFile = TK.vocabSize tkEdit
        andalso TK.encode tkFile specInput = specIds);
      check ("PQ BPE merges 2000-byte string to 500 x 'abab'",
        Vector.length longIds = 500
        andalso Vector.all (fn id => id = ababId) longIds);
      check ("decodeBytes preserves raw invalid UTF-8 bytes while decode replaces with U+FFFD",
        rawBytes = Word8Vector.fromList [0wxFF, 0wx41]
        andalso replStr = "\239\191\189A")
    end

  fun testTiktokenValidationAndLimits () =
    let
      val tinyLim : L.t = {
        maxInputBytes = 128,
        maxTokens = 4,
        maxVocabSize = 4,
        maxMerges = 2,
        maxAffixRules = 4,
        maxCompoundDepth = 2,
        maxSuggestions = 2,
        maxChartLen = 8,
        maxBeamWidth = 4,
        maxDecompressedBytes = 64
      }
      val pat = TK.presetPattern TK.R50kBase
    in
      raises ("rejects malformed rank line without space", isErr E.Format, fn () =>
        TK.fromRankString {limits = tinyLim, pattern = pat, specialTokens = []} "YQ==\n");
      raises ("rejects invalid Base64", isErr E.Format, fn () =>
        TK.fromRankString {limits = tinyLim, pattern = pat, specialTokens = []} "!!! 0\n");
      raises ("rejects duplicate rank", isErr E.Vocab, fn () =>
        TK.fromRankString {limits = tinyLim, pattern = pat, specialTokens = []} "YQ== 0\nYg== 0\n");
      raises ("rejects duplicate byte sequence", isErr E.Vocab, fn () =>
        TK.fromRankString {limits = tinyLim, pattern = pat, specialTokens = []} "YQ== 0\nYQ== 1\n");
      raises ("rejects special token colliding id", isErr E.Vocab, fn () =>
        TK.fromRankString {limits = tinyLim, pattern = pat, specialTokens = [("<|s|>", 0)]} "YQ== 0\n");
      raises ("rejects vocab exceeding maxVocabSize", isErr E.LimitExceeded, fn () =>
        TK.fromRankString {limits = tinyLim, pattern = pat, specialTokens = []}
          "YQ== 0\nYg== 1\nYw== 2\nZA== 3\nZQ== 4\n");
      let
        val tk = TK.fromRankString {limits = tinyLim, pattern = pat, specialTokens = []} "YQ== 0\n"
      in
        raises ("rejects unknown byte on encode", isErr E.Vocab, fn () =>
          TK.encode tk "b");
        raises ("rejects output exceeding maxTokens", isErr E.LimitExceeded, fn () =>
          TK.encode tk "aaaaa");
        raises ("rejects unknown id on decode", isErr E.Vocab, fn () =>
          TK.decode tk (Vector.fromList [999]))
      end
    end

  fun testAuditRegressions () =
    let
      val ms = "\226\150\129"
      val empty = Word8Vector.fromList []
      val charmap = buildSyntheticCharmapAtoTilde ()
      val tightLim : L.t = {
        maxInputBytes = 1024,
        maxTokens = 64,
        maxVocabSize = 64,
        maxMerges = 64,
        maxAffixRules = 4,
        maxCompoundDepth = 2,
        maxSuggestions = 2,
        maxChartLen = 8,
        maxBeamWidth = 4,
        maxDecompressedBytes = 400
      }

      (* 1. SentencePiece rejects NaN piece score & out-of-range negative bosId *)
      val nanProto = buildSyntheticModelProto {
        pieces = [("<unk>", 0.0, 2), ("a", 0.0 / 0.0, 1)],
        modelType = 1, vocabSize = 2, byteFallback = false,
        unkId = 0, bosId = ~1, eosId = ~1, padId = ~1,
        normName = "identity", charmap = empty,
        addDummyPrefix = false, removeExtraWs = false, escapeWs = false
      }
      val negBosProto = buildSyntheticModelProto {
        pieces = [("<unk>", 0.0, 2), ("a", ~1.0, 1)],
        modelType = 1, vocabSize = 2, byteFallback = false,
        unkId = 0, bosId = ~2, eosId = ~1, padId = ~1,
        normName = "identity", charmap = empty,
        addDummyPrefix = false, removeExtraWs = false, escapeWs = false
      }

      (* 2. Precompiled charmap handles NUL bytes safely & enforces maxDecompressedBytes *)
      val cmProto = buildSyntheticModelProto {
        pieces = [
          ("<unk>", 0.0, 2), (ms, ~5.0, 1), ("tilde", ~1.0, 1),
          (ms ^ "tilde", ~1.0, 1), ("\000", ~2.0, 1)
        ],
        modelType = 1, vocabSize = 5, byteFallback = false,
        unkId = 0, bosId = ~1, eosId = ~1, padId = ~1,
        normName = "nmt_nfkc", charmap = charmap,
        addDummyPrefix = false, removeExtraWs = false, escapeWs = false
      }
      val spCm = SP.fromModelBytes tightLim cmProto
      val nulIds = SP.encodeIds spCm "A\000A"
      val manyAs = String.implode (List.tabulate (100, fn _ => #"A")) (* 100 -> 500 bytes > 400 *)

      (* 3. encodeSample rejects non-finite alpha & handles huge finite alpha cleanly *)
      val spSampleProto = buildSyntheticModelProto {
        pieces = [
          ("<unk>", 0.0, 2), (ms ^ "hello", ~1.0, 1), (ms ^ "he", ~2.2, 1),
          ("llo", ~2.3, 1), (ms, ~5.0, 1)
        ],
        modelType = 1, vocabSize = 5, byteFallback = false,
        unkId = 0, bosId = ~1, eosId = ~1, padId = ~1,
        normName = "identity", charmap = empty,
        addDummyPrefix = true, removeExtraWs = true, escapeWs = true
      }
      val spSample = SP.fromModelBytes L.strict spSampleProto
      val viterbiHello = SP.encodeIds spSample "hello"
      val hugeAlphaFfbs = SP.encodeSample spSample {nbestSize = ~1, alpha = 1.0e305, seed = 0w7} "hello"
      val hugeAlphaAstar = SP.encodeSample spSample {nbestSize = 5, alpha = 1.0e305, seed = 0w7} "hello"

      (* 4. Partial byte-fallback in SentencePiece falls back cleanly to <unk> without partial bytes *)
      val partialBfProto = buildSyntheticModelProto {
        pieces = [
          ("<unk>", 0.0, 2), (ms ^ "hi", ~1.0, 1),
          ("<0xF0>", ~4.0, 6), ("<0x9F>", ~4.0, 6)
        ],
        modelType = 1, vocabSize = 4, byteFallback = true,
        unkId = 0, bosId = ~1, eosId = ~1, padId = ~1,
        normName = "identity", charmap = empty,
        addDummyPrefix = true, removeExtraWs = true, escapeWs = true
      }
      val spPartialBf = SP.fromModelBytes L.strict partialBfProto
      val partialBfIds = SP.encodeIds spPartialBf "hi\240\159\152\128"

      (* 5. SentencePiece Word model with escapeWs=false splits on spaces *)
      val wordNoEscProto = buildSyntheticModelProto {
        pieces = [("<unk>", 0.0, 2), ("cat", 0.0, 1), ("dog", 0.0, 1)],
        modelType = 3, vocabSize = 3, byteFallback = false,
        unkId = 0, bosId = ~1, eosId = ~1, padId = ~1,
        normName = "identity", charmap = empty,
        addDummyPrefix = false, removeExtraWs = true, escapeWs = false
      }
      val spWordNoEsc = SP.fromModelBytes L.strict wordNoEscProto
      val wordNoEscIds = SP.encodeIds spWordNoEsc "cat   dog"

      (* 6. SentencePiece BPE toTokenizer emits all valid splits for multi-way merge pieces *)
      val bpeMultiProto = buildSyntheticModelProto {
        pieces = [
          ("<unk>", 0.0, 2), ("a", ~10.0, 1), ("b", ~10.0, 1), ("c", ~10.0, 1),
          ("ab", ~1.0, 1), ("bc", ~5.0, 1), ("abc", ~2.0, 1)
        ],
        modelType = 2, vocabSize = 7, byteFallback = false,
        unkId = 0, bosId = ~1, eosId = ~1, padId = ~1,
        normName = "identity", charmap = empty,
        addDummyPrefix = false, removeExtraWs = false, escapeWs = false
      }
      val spBpeMulti = SP.fromModelBytes L.strict bpeMultiProto
      val tokBpeMulti = SP.toTokenizer spBpeMulti
      val encBpeMulti = T.encode (tokBpeMulti, {addSpecialTokens = false, truncation = NONE, padding = NONE}) "abc"

      (* 7. SentencePiece decodeIds enforces maxDecompressedBytes *)
      val bigPiece = String.implode (List.tabulate (100, fn _ => #"x"))
      val bigPieceProto = buildSyntheticModelProto {
        pieces = [("<unk>", 0.0, 2), (bigPiece, ~1.0, 1)],
        modelType = 1, vocabSize = 2, byteFallback = false,
        unkId = 0, bosId = ~1, eosId = ~1, padId = ~1,
        normName = "identity", charmap = empty,
        addDummyPrefix = false, removeExtraWs = false, escapeWs = false
      }
      val spBigPiece = SP.fromModelBytes tightLim bigPieceProto

      (* 8. Tiktoken UTF-8 BOM parsing & decodeBytes output bomb cap *)
      val bomTk = TK.fromRankString {
        limits = tightLim,
        pattern = TK.presetPattern TK.R50kBase,
        specialTokens = []
      } ("\239\187\191" ^ Base64.encodeString bigPiece ^ " 0\nYQ== 1\n")
    in
      raises ("SentencePiece rejects NaN piece score", isErr E.Format, fn () =>
        SP.fromModelBytes L.strict nanProto);
      raises ("SentencePiece rejects bosId < ~1", isErr E.Model, fn () =>
        SP.fromModelBytes L.strict negBosProto);
      check ("SentencePiece precompiled charmap safely handles NUL bytes",
        vecToList nulIds = [2, 4, 2]);
      raises ("SentencePiece precompiled charmap rejects expansion > maxDecompressedBytes",
        isErr E.LimitExceeded, fn () => SP.encodeIds spCm manyAs);
      raises ("SentencePiece encodeSample rejects +inf alpha", isErr E.Format, fn () =>
        SP.encodeSample spSample {nbestSize = ~1, alpha = Real.posInf, seed = 0w1} "hello");
      check ("SentencePiece FFBS and A* handle huge finite alpha without unreachable crash",
        hugeAlphaFfbs = viterbiHello andalso hugeAlphaAstar = viterbiHello);
      check ("SentencePiece partial byte-fallback reverts cleanly to <unk> without partial bytes",
        vecToList partialBfIds = [1, 0]);
      check ("SentencePiece Word model with escapeWs=false splits on whitespace",
        vecToList wordNoEscIds = [1, 2]);
      check ("SentencePiece BPE toTokenizer handles secondary split ('ab' + 'c' -> 'abc')",
        vecToList (SP.encodeIds spBpeMulti "abc") = [6]
        andalso vecToList (T.ids encBpeMulti) = [6]);
      raises ("SentencePiece decodeIds rejects expansion > maxDecompressedBytes",
        isErr E.LimitExceeded, fn () => SP.decodeIds spBigPiece (Vector.fromList [1, 1, 1, 1, 1]));
      check ("Tiktoken strips UTF-8 BOM from rank table",
        vecToList (TK.encode bomTk "a") = [1]);
      raises ("Tiktoken decodeBytes rejects expansion > maxDecompressedBytes",
        isErr E.LimitExceeded, fn () => TK.decodeBytes bomTk (Vector.fromList [0, 0, 0, 0, 0]))
    end

  val tests =
    Test.describe "nlp/sentencepiece-tiktoken"
      [Test.it "sentencepiece-protobuf-viterbi-ffbs-tokenizer" testSentencePieceProtobufAndViterbi,
       Test.it "sentencepiece-bpe-word-char-models" testSentencePieceOtherModelTypes,
       Test.it "sentencepiece-unigram-em-trainer" testSentencePieceUnigramTrainer,
       Test.it "sentencepiece-protobuf-and-charmap-bombs" testSentencePieceBombs,
       Test.it "tiktoken-presets-pq-bpe-offsets-specials" testTiktokenPresetsAndBpe,
       Test.it "tiktoken-validation-and-limits" testTiktokenValidationAndLimits,
       Test.it "audit-regressions" testAuditRegressions]
end

structure SentencePieceTiktokenMain =
  Main (struct val name = "nlp/sentencepiece-tiktoken" val tests = SentencePieceTiktokenTests.tests end)
val () = SentencePieceTiktokenMain.main ()
