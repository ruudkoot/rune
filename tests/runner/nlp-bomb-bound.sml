(* M18b capped-heap bomb-resistance & streaming proof for lib/nlp and lib/nlp/speech
   inside a hard 16 MiB VM heap cap (--heap-size 16777216 --heap-limit 16777216):
     1. tokenizer-bombs: 100M merges/trie pre-allocation & deep Sequence normalizer nesting
     2. sentencepiece-bombs: malicious varints & cyclic double-array trie in precompiled_charsmap
     3. pcre-backtrack-bomb: PcreLite catastrophic backtracking caught by PCRE-STEPS
     4. hunspell-affix-bombs: PFX 999999999 header, .dic cap, cyclic COMPOUNDFLAG & PFX loop
     5. hunspell-gz-bomb: .gz decompression bomb exceeding maxDecompressedBytes
     6. parse-sexpr-cky-bombs: 100k-deep PTB S-expr & CKY/Earley maxChartLen bomb
     7. conllu-bombs: 500k FEATS & 500k HEAD bombs in NlpCorpus
     8. ssml-bombs: W3C SSML billion-laughs entity bomb & deep-nesting bomb
     9. gguf-bombs: GGUF v3 header claiming 10^9 tensors / 10^12-element tensor shape
    10. speech-stft-bombs: oversized audio/STFT frame bombs via SpeechFeature.stftWithLimits
    11. streaming-100k-conllu-and-50mb-text: O(1) heap streaming of 100k CoNLL-U sentences & 50 MB text *)
structure NlpBombBound =
struct
  structure NE = NlpError
  structure NL = NlpLimits
  structure TK = Tokenizer
  structure BPE = BpeTokenizer
  structure SP = SentencePiece
  structure H = Hunspell
  structure NP = NlpParse
  structure NC = NlpCorpus
  structure NS = NlpSegment
  structure NEv = NlpEval
  structure SE = SpeechError
  structure SL = SpeechLimits
  structure SS = SpeechSsml
  structure SF = SpeechFeature
  structure SW = SpeechWhisper

  fun raisesNlp (name : string, cats : NE.category list, f : unit -> 'a) : bool =
    (ignore (f ());
     print ("FAIL " ^ name ^ ": expected rejection\n");
     false)
    handle ex =>
      case ex of
        NE.Error {category, ...} =>
          if List.exists (fn c => c = category) cats then true
          else (print ("FAIL " ^ name ^ ": unexpected NlpError: " ^ NE.exnToString ex ^ "\n"); false)
      | _ => (print ("FAIL " ^ name ^ ": unexpected exception: " ^ General.exnMessage ex ^ "\n"); false)

  fun raisesSpeech (name : string, cats : SE.error_code list, f : unit -> 'a) : bool =
    (ignore (f ());
     print ("FAIL " ^ name ^ ": expected rejection\n");
     false)
    handle ex =>
      case ex of
        SE.Error {code, ...} =>
          if List.exists (fn c => c = code) cats then true
          else (print ("FAIL " ^ name ^ ": unexpected SpeechError: " ^ SE.exnToString ex ^ "\n"); false)
      | _ => (print ("FAIL " ^ name ^ ": unexpected exception: " ^ General.exnMessage ex ^ "\n"); false)

  fun raisesRegex (name : string, codes : string list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn Regex.RegexError {code, ...} => List.exists (fn c => c = code) codes | _ => false
    }

  (* ---- 1. Tokenizer bombs (100M merges/trie pre-allocation & nested Sequence) ---- *)

  fun testTokenizerBombs () : bool =
    let
      (* Tiny Precompiled normalizer header claiming 100,000,000 trie bytes (0x05F5E100 LE) *)
      val hugePrecompiledBytes =
        Word8Vector.fromList [0wx00, 0wxE1, 0wxF5, 0wx05, 0w0, 0w0, 0w0, 0w0]
      val hugePrecompiledJson =
        "{\"added_tokens\":[],"
        ^ "\"normalizer\":{\"type\":\"Precompiled\",\"precompiled_charsmap\":\"AADh9QUAAAA=\"},"
        ^ "\"model\":{\"type\":\"WordLevel\",\"unk_token\":\"a\",\"vocab\":{\"a\":0}}}"

      (* Nested Sequence normalizer depth 80 (> maxStageDepth 64) *)
      val deepSeqJson =
        "{\"added_tokens\":[],"
        ^ "\"normalizer\":"
        ^ BombHarness.repeatStr ("{\"type\":\"Sequence\",\"normalizers\":[", 80)
        ^ "{\"type\":\"Lowercase\"}"
        ^ BombHarness.repeatStr ("]}", 80)
        ^ ",\"model\":{\"type\":\"WordLevel\",\"unk_token\":\"a\",\"vocab\":{\"a\":0}}}"

      val deepNorm =
        let
          fun nest (0, acc) = acc
            | nest (k, acc) = nest (k - 1, TK.NormSequence [acc])
        in
          nest (80, TK.NormLowercase)
        end

      (* Tight maxMerges limit rejecting declared merges before building pair table *)
      val tightMergesLim : NL.t = {
        maxInputBytes = #maxInputBytes NL.defaults,
        maxTokens = #maxTokens NL.defaults,
        maxVocabSize = #maxVocabSize NL.defaults,
        maxMerges = 4,
        maxAffixRules = #maxAffixRules NL.defaults,
        maxCompoundDepth = #maxCompoundDepth NL.defaults,
        maxSuggestions = #maxSuggestions NL.defaults,
        maxChartLen = #maxChartLen NL.defaults,
        maxBeamWidth = #maxBeamWidth NL.defaults,
        maxDecompressedBytes = #maxDecompressedBytes NL.defaults
      }
      val mergesJson =
        "{\"added_tokens\":[],\"model\":{\"type\":\"BPE\",\"unk_token\":\"a\","
        ^ "\"vocab\":{\"a\":0,\"b\":1,\"ab\":2},"
        ^ "\"merges\":[\"a b\",\"a b\",\"a b\",\"a b\",\"a b\",\"a b\"]}}"
      val mergesTxt = BombHarness.repeatStr ("a b\n", 10)
    in
      raisesNlp ("tok-precompiled-100m-defaults", [NE.LimitExceeded], fn () =>
        TK.fromJsonString NL.defaults hugePrecompiledJson)
      andalso raisesNlp ("tok-precompiled-parts", [NE.LimitExceeded], fn () =>
        TK.fromParts NL.defaults {
          normalizer = SOME (TK.NormPrecompiled hugePrecompiledBytes),
          preTokenizer = NONE,
          model = TK.ModelWordLevel {vocab = [("a", 0)], unkToken = "a"},
          postProcessor = NONE,
          decoder = NONE,
          addedTokens = [],
          truncation = NONE,
          padding = NONE
        })
      andalso raisesNlp ("tok-json-nested-sequence-80", [NE.LimitExceeded], fn () =>
        TK.fromJsonString NL.defaults deepSeqJson)
      andalso raisesNlp ("tok-parts-nested-sequence-80", [NE.LimitExceeded], fn () =>
        TK.fromParts NL.defaults {
          normalizer = SOME deepNorm,
          preTokenizer = NONE,
          model = TK.ModelWordLevel {vocab = [("a", 0)], unkToken = "a"},
          postProcessor = NONE,
          decoder = NONE,
          addedTokens = [],
          truncation = NONE,
          padding = NONE
        })
      andalso raisesNlp ("tok-json-merges-cap", [NE.LimitExceeded], fn () =>
        TK.fromJsonString tightMergesLim mergesJson)
      andalso raisesNlp ("bpe-gpt2-merges-cap", [NE.LimitExceeded], fn () =>
        BPE.fromGpt2Strings tightMergesLim {
          vocabJson = "{\"a\":0,\"b\":1,\"ab\":2}",
          mergesTxt = mergesTxt
        })
    end

  (* ---- 2. SentencePiece bombs (malicious varints & cyclic precompiled_charsmap) ---- *)

  fun buildMinimalSpModel (charmap : Word8Vector.vector) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 256
      fun pushTag (b, f, w) = Leb128.pushUnsigned (b, IntInf.fromInt (f * 8 + w))
      fun pushStr (b, f, s) =
        (pushTag (b, f, 2);
         Leb128.pushUnsigned (b, IntInf.fromInt (String.size s));
         ByteBuf.pushString (b, s))
      fun pushBytes (b, f, v) =
        (pushTag (b, f, 2);
         Leb128.pushUnsigned (b, IntInf.fromInt (Word8Vector.length v));
         ByteBuf.pushBytes (b, v))

      fun pushVarintI (b, n) =
        if n >= 0 then Leb128.pushUnsigned (b, IntInf.fromInt n)
        else Leb128.pushUnsigned (b, Word64.toLargeInt (Word64.fromLargeInt (IntInf.fromInt n)))

      val pb = ByteBuf.new 32
      val () = (pushStr (pb, 1, "<unk>"); pushTag (pb, 2, 5); ByteBuf.pushF32LE (pb, 0.0);
                pushTag (pb, 3, 0); Leb128.pushUnsigned (pb, IntInf.fromInt 2))
      val () = pushBytes (buf, 1, ByteBuf.toVector pb)

      val tb = ByteBuf.new 64
      val () = (pushTag (tb, 3, 0); Leb128.pushUnsigned (tb, IntInf.fromInt 1);
                pushTag (tb, 4, 0); Leb128.pushUnsigned (tb, IntInf.fromInt 1);
                pushTag (tb, 40, 0); pushVarintI (tb, 0);
                pushTag (tb, 41, 0); pushVarintI (tb, ~1);
                pushTag (tb, 42, 0); pushVarintI (tb, ~1);
                pushTag (tb, 43, 0); pushVarintI (tb, ~1))
      val () = pushBytes (buf, 2, ByteBuf.toVector tb)

      val nb = ByteBuf.new 128
      val () = (pushStr (nb, 1, "nmt_nfkc");
                pushBytes (nb, 2, charmap);
                pushTag (nb, 3, 0); ByteBuf.pushIntByte (nb, 1))
      val () = pushBytes (buf, 3, ByteBuf.toVector nb)
    in
      ByteBuf.toVector buf
    end

  fun buildCyclicCharmap () : Word8Vector.vector =
    let
      val numUnits = 128
      val units = Array.array (numUnits, 0wxFFFFFFFF : Word32.word)
      val () = Array.update (units, 0, 0wx400)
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

  fun testSentencePieceBombs () : bool =
    let
      val overlongVarint =
        Word8Vector.fromList (0wx08 :: List.tabulate (11, fn _ => 0wx80) @ [0wx01])
      (* Field 1 (length-delimited) claiming 100,000,000 bytes (0x05F5E100 = 80 C2 D7 2F) *)
      val hugeLenVarint =
        Word8Vector.fromList [0wx0A, 0wx80, 0wxC2, 0wxD7, 0wx2F]
      val cyclicProto = buildMinimalSpModel (buildCyclicCharmap ())
    in
      raisesNlp ("sp-overlong-varint", [NE.Format], fn () =>
        SP.fromModelBytes NL.defaults overlongVarint)
      andalso raisesNlp ("sp-100m-len-varint", [NE.LimitExceeded, NE.Format], fn () =>
        SP.fromModelBytes NL.defaults hugeLenVarint)
      andalso raisesNlp ("sp-cyclic-charmap-trie", [NE.Format], fn () =>
        SP.fromModelBytes NL.defaults cyclicProto)
    end

  (* ---- 3. Regex.PcreLite catastrophic backtracking bomb ---- *)

  fun testPcreBacktrackBomb () : bool =
    let
      val nfaRe = Regex.compile {
        dialect = Regex.PcreLite, flags = Regex.defaultFlags, maxSteps = NONE
      } "(a+)+b"
      val evilReBounded = Regex.compile {
        dialect = Regex.PcreLite, flags = Regex.defaultFlags, maxSteps = SOME 500
      } "^(?=(a+)+(a+)+\\1\\2c)"
      val evilReDefault = Regex.compile {
        dialect = Regex.PcreLite, flags = Regex.defaultFlags, maxSteps = NONE
      } "^(a+)(a+)(a+)(a+)(a+)(a+)\\1\\2\\3\\4\\5\\6c$"
      val hay24 = BombHarness.repeatStr ("a", 24) ^ "!"
      val hay100 = BombHarness.repeatStr ("a", 100) ^ "!"
    in
      (* Linear-time Thompson NFA finishes without hanging on (a+)+b *)
      not (Regex.isMatch (nfaRe, hay24))
      andalso raisesRegex ("pcre-steps-lookahead-bomb", ["PCRE-STEPS"], fn () =>
        Regex.isMatch (evilReBounded, hay24))
      andalso raisesRegex ("pcre-steps-default-limit-bomb", ["PCRE-STEPS"], fn () =>
        Regex.isMatch (evilReDefault, hay100))
    end

  (* ---- 4. Hunspell .aff cyclic COMPOUNDFLAG / PFX 999999999 bombs ---- *)

  fun testHunspellAffixBombs () : bool =
    let
      val affCompoundBomb =
        "SET UTF-8\nCOMPOUNDFLAG C\nCOMPOUNDMIN 1\nCOMPOUNDWORDMAX 1000\n"
      val dicCompoundBomb = "3\na/C\naa/C\naaa/C\n"
      val dComp = H.loadStrings {
        limits = NL.defaults, aff = affCompoundBomb, dic = dicCompoundBomb
      }
      val longCompoundQuery = BombHarness.repeatStr ("a", 120) ^ "z"

      val affCyclicPfx = "SET UTF-8\nPFX A Y 1\nPFX A 0 pre/A .\n"
      val dicCyclicPfx = "1\ntest/A\n"
      val dPfx = H.loadStrings {
        limits = NL.defaults, aff = affCyclicPfx, dic = dicCyclicPfx
      }
      val longPfxQuery = BombHarness.repeatStr ("pre", 40) ^ "test"
    in
      raisesNlp ("hunspell-pfx-999999999", [NE.LimitExceeded], fn () =>
        H.loadStrings {limits = NL.defaults, aff = "PFX A Y 999999999\n", dic = "0\n"})
      andalso raisesNlp ("hunspell-dic-999999999", [NE.LimitExceeded], fn () =>
        H.loadStrings {limits = NL.defaults, aff = "", dic = "999999999\n"})
      (* Cyclic COMPOUNDFLAG & PFX continuation are bounded and reject non-words without OOM *)
      andalso not (H.check dComp longCompoundQuery)
      andalso not (H.check dPfx longPfxQuery)
    end

  (* ---- 5. Hunspell .gz decompression bomb (maxDecompressedBytes) ---- *)

  fun testHunspellGzBomb () : bool =
    let
      val affPath = "/tmp/rune_nlp_bomb_test.aff"
      val dicPath = "/tmp/rune_nlp_bomb_test.dic.gz"
      val affBytes = Byte.stringToBytes "SET UTF-8\n"
      (* 2 MiB zeros compresses tiny, exceeds NlpLimits.strict.maxDecompressedBytes (1 MiB) *)
      val twoMibZeros = Word8Vector.tabulate (2 * 1024 * 1024, fn _ => 0w65)
      val bombGzBytes = Gzip.compress Deflate.Default twoMibZeros
      val () = (
        FileIo.writeBytes (affPath, affBytes);
        FileIo.writeBytes (dicPath, bombGzBytes)
      )
      fun cleanup () = (
        (OS.FileSys.remove affPath) handle _ => ();
        (OS.FileSys.remove dicPath) handle _ => ()
      )
      val ok =
        raisesNlp ("hunspell-gz-decompression-bomb", [NE.LimitExceeded], fn () =>
          H.loadFiles {limits = NL.strict, affPath = affPath, dicPath = dicPath})
        handle ex => (cleanup (); raise ex)
    in
      cleanup ();
      ok
    end

  (* ---- 6. NlpParse 100k-deep PTB S-expr & CKY maxChartLen bombs ---- *)

  fun testParseSexprAndCkyBombs () : bool =
    let
      val deepSexpr =
        BombHarness.repeatStr ("(S ", 100000)
        ^ "(NN x)"
        ^ BombHarness.repeatStr (")", 100000)
      val baseTree = NP.treeFromSexpr NL.defaults "(S (NN x) (VB y))"
      val pcfg = NP.inducePcfg [baseTree]
      val hugeSent = Vector.tabulate (300, fn _ => ("NN", "x"))
    in
      raisesNlp ("parse-sexpr-100k-depth", [NE.LimitExceeded], fn () =>
        NP.treeFromSexpr NL.defaults deepSexpr)
      andalso raisesNlp ("parse-cky-maxChartLen-300", [NE.LimitExceeded], fn () =>
        NP.parseCky NL.defaults pcfg hugeSent)
      andalso raisesNlp ("parse-earley-maxChartLen-300", [NE.LimitExceeded], fn () =>
        NP.parseEarley NL.defaults pcfg hugeSent)
    end

  (* ---- 7. NlpCorpus CoNLL-U 500k FEATS / HEAD bombs ---- *)

  fun testConlluBombs () : bool =
    let
      val featBomb =
        "1\ta\ta\tNOUN\t_\t"
        ^ BombHarness.repeatStr ("a=1|", 500000)
        ^ "z=1\t0\troot\t_\t_\n"
      val headBomb = "1\ta\ta\tNOUN\t_\t_\t500000\troot\t_\t_\n"
    in
      raisesNlp ("conllu-500k-feats-bomb", [NE.LimitExceeded], fn () =>
        NC.parseConlluString NL.strict featBomb)
      andalso raisesNlp ("conllu-500k-head-bomb", [NE.LimitExceeded], fn () =>
        NC.parseConlluString NL.defaults headBomb)
    end

  (* ---- 8. SpeechSsml billion-laughs & deep-nesting bombs ---- *)

  fun testSsmlBombs () : bool =
    let
      val lolXml =
        "<!DOCTYPE speak ["
        ^ "<!ENTITY a \"ha\">"
        ^ "<!ENTITY b \"&a;&a;&a;&a;&a;&a;&a;&a;&a;&a;\">"
        ^ "<!ENTITY c \"&b;&b;&b;&b;&b;&b;&b;&b;&b;&b;\">"
        ^ "<!ENTITY d \"&c;&c;&c;&c;&c;&c;&c;&c;&c;&c;\">"
        ^ "]><speak>&d;</speak>"
      val deepXml =
        "<speak>"
        ^ BombHarness.repeatStr ("<prosody rate=\"1.0\">", 100)
        ^ "boom"
        ^ BombHarness.repeatStr ("</prosody>", 100)
        ^ "</speak>"
    in
      raisesSpeech ("ssml-billion-laughs", [SE.LimitExceeded, SE.SsmlSyntax], fn () =>
        SS.parseWithLimits SL.strict lolXml)
      andalso raisesSpeech ("ssml-depth-100", [SE.LimitExceeded], fn () =>
        SS.parseWithLimits SL.default deepXml)
    end

  (* ---- 9. SpeechWhisper GGUF v3 10^9 tensors / 10^12 shape bombs ---- *)

  fun pushGgufStr (b : ByteBuf.t, s : string) : unit =
    (ByteBuf.pushU64LE (b, IntInf.fromInt (String.size s));
     ByteBuf.pushString (b, s))

  fun pushGgufTensorInfo (b : ByteBuf.t, name : string, dims : int list, ggmlType : int, off : int) : unit =
    (pushGgufStr (b, name);
     ByteBuf.pushU32LE (b, Word32.fromInt (List.length dims));
     List.app (fn d => ByteBuf.pushU64LE (b, IntInf.fromInt d)) dims;
     ByteBuf.pushU32LE (b, Word32.fromInt ggmlType);
     ByteBuf.pushU64LE (b, IntInf.fromInt off))

  fun testGgufBombs () : bool =
    let
      val tensorCountBomb = ByteBuf.new 32
      val () = (
        ByteBuf.pushString (tensorCountBomb, "GGUF");
        ByteBuf.pushU32LE (tensorCountBomb, 0w3);
        ByteBuf.pushU64LE (tensorCountBomb, IntInf.fromInt 1000000000);
        ByteBuf.pushU64LE (tensorCountBomb, IntInf.fromInt 0)
      )
      val shapeBomb = ByteBuf.new 64
      val () = (
        ByteBuf.pushString (shapeBomb, "GGUF");
        ByteBuf.pushU32LE (shapeBomb, 0w3);
        ByteBuf.pushU64LE (shapeBomb, IntInf.fromInt 1);
        ByteBuf.pushU64LE (shapeBomb, IntInf.fromInt 0);
        pushGgufTensorInfo (shapeBomb, "bomb", [1000000, 1000000], 0, 0)
      )
      val kvCountBomb = ByteBuf.new 32
      val () = (
        ByteBuf.pushString (kvCountBomb, "GGUF");
        ByteBuf.pushU32LE (kvCountBomb, 0w3);
        ByteBuf.pushU64LE (kvCountBomb, IntInf.fromInt 0);
        ByteBuf.pushU64LE (kvCountBomb, IntInf.fromInt 1000000000)
      )
    in
      raisesSpeech ("gguf-1e9-tensors", [SE.LimitExceeded], fn () =>
        SW.loadGgufWithLimits SL.default (ByteBuf.toVector tensorCountBomb))
      andalso raisesSpeech ("gguf-1e12-shape", [SE.LimitExceeded], fn () =>
        SW.loadGgufWithLimits SL.default (ByteBuf.toVector shapeBomb))
      andalso raisesSpeech ("gguf-1e9-kv", [SE.LimitExceeded], fn () =>
        SW.loadGgufWithLimits SL.default (ByteBuf.toVector kvCountBomb))
    end

  (* ---- 10. SpeechFeature oversized audio / STFT frame bombs ---- *)

  fun testSpeechStftBombs () : bool =
    let
      val tiny = Audio.silence {
        frames = 64, sampleRate = 16000, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      }
      val clip2000 = Audio.silence {
        frames = 2000, sampleRate = 16000, format = Audio.F32,
        layout = Audio.Mono, packing = Audio.Interleaved
      }
      val strictFrames : SL.t = {
        maxAudioFrames = 500,
        maxSampleRate = 48000,
        maxFftSize = 512,
        maxModelBytes = IntInf.fromInt 1024,
        maxTensors = 16,
        maxSsmlDepth = 8,
        maxBeamWidth = 4,
        maxDecodeTokens = 64
      }
    in
      raisesSpeech ("stftWithLimits-oversized-frames", [SE.LimitExceeded], fn () =>
        SF.stftWithLimits strictFrames {
          nFft = 64, hopLength = 32, winLength = 64, window = SF.Hann, center = true
        } clip2000)
      andalso raisesSpeech ("stft-oversized-nFft", [SE.LimitExceeded], fn () =>
        SF.stft {
          nFft = 1000000, hopLength = 160, winLength = 400, window = SF.Hann, center = true
        } tiny)
      andalso raisesSpeech ("whisperLogMelWithLimits-oversized-frames", [SE.LimitExceeded], fn () =>
        SF.whisperLogMelWithLimits strictFrames {nMels = 80} clip2000)
    end

  (* ---- 11. 16 MiB bounded-memory streaming proof (100k CoNLL-U + 50 MB text) ---- *)

  fun testStreamingBoundedHeap () : bool =
    let
      (* Part A: 100,000 CoNLL-U sentences: stream-parse, tokenize, stem, and evaluate *)
      val targetSents = 100000
      val sentLines = Vector.fromList [
        "# sent_id = st",
        "# text = the dogs running quickly",
        "1\tthe\tthe\tDET\tDT\t_\t2\tdet\t_\t_",
        "2\tdogs\tdog\tNOUN\tNNS\t_\t3\tnsubj\t_\t_",
        "3\trunning\trun\tVERB\tVBG\t_\t0\troot\t_\t_",
        "4\tquickly\tquick\tADV\tRB\t_\t3\tadvmod\t_\t_",
        ""
      ]
      val sentIdx = ref 0
      val lineIdx = ref 0
      fun pull100k () : string option =
        if !sentIdx >= targetSents then NONE
        else
          let val k = !lineIdx
          in
            if k < 6 then (lineIdx := k + 1; SOME (Vector.sub (sentLines, k)))
            else (lineIdx := 0; sentIdx := !sentIdx + 1; SOME "")
          end

      val conlluSents = ref 0
      val conlluTokens = ref 0
      val conlluHits = ref 0
      val conlluRefLen = ref 0

      fun onConlluSentence (sent : NC.conllu_sentence) : unit =
        let
          val _ = conlluSents := !conlluSents + 1
          val textStr = case #text sent of SOME s => s | NONE => ""
          val segToks = NS.wordBreakWords textStr
          val nToks = Vector.length (#tokens sent)
          val _ = conlluTokens := !conlluTokens + nToks
          (* Stem tokenized forms and evaluate WER against gold lemmas *)
          val hypStems =
            Vector.foldr (fn (tok : NlpDoc.token, acc) =>
              Stemmer.stem Stemmer.English (#form tok) :: acc) [] segToks
          val goldLemmas =
            Vector.foldr (fn (t : NC.conllu_token, acc) =>
              (case #lemma t of SOME l => l | NONE => #form t) :: acc) [] (#tokens sent)
          val werRes = NEv.wer {ref = goldLemmas, hyp = hypStems}
          val cnt = #counts werRes
        in
          conlluHits := !conlluHits + #hits cnt;
          conlluRefLen := !conlluRefLen + #refLen cnt
        end

      val () = NC.streamConlluLines NL.defaults pull100k onConlluSentence

      (* Part B: Stream 50 MiB synthetic text in ~4 KiB chunks:
         tokenize, stem, and evaluate incrementally in O(1) live heap *)
      val targetBytes = 50 * 1024 * 1024
      val sentenceUnit = "the dogs running quickly jumped over lazy cats. "
      (* 48 bytes * 85 = 4080 bytes per chunk -> 12851 chunks > 52,428,800 bytes *)
      val chunkStr = BombHarness.repeatStr (sentenceUnit, 85)
      val chunkSize = String.size chunkStr
      val goldUnitStems = ["the", "dog", "run", "quick", "jump", "over", "lazi", "cat"]

      val streamedBytes = ref 0
      val streamedWords = ref 0
      val streamedMatched = ref 0

      fun streamChunks () : unit =
        if !streamedBytes >= targetBytes then ()
        else
          let
            val words = NS.wordBreakWords chunkStr
            val n = Vector.length words
            (* Verify stemmer & evaluator on each chunk without retaining chunk strings *)
            fun checkAll (i, matched) =
              if i >= n then matched
              else
                let
                  val w = #form (Vector.sub (words, i))
                  val st = Stemmer.stem Stemmer.English w
                  val expected = List.nth (goldUnitStems, i mod 8)
                in
                  checkAll (i + 1, if st = expected then matched + 1 else matched)
                end
            val matched = checkAll (0, 0)
            val sampleHyp = List.tabulate (8, fn k =>
              Stemmer.stem Stemmer.English (#form (Vector.sub (words, k))))
            val sampleWer = NEv.wer {ref = goldUnitStems, hyp = sampleHyp}
            val () =
              if #hits (#counts sampleWer) <> 8 then
                raise Fail "streaming evaluation mismatch"
              else ()
          in
            streamedBytes := !streamedBytes + chunkSize;
            streamedWords := !streamedWords + n;
            streamedMatched := !streamedMatched + matched;
            streamChunks ()
          end

      val () = streamChunks ()
      val conlluOk =
        !conlluSents = targetSents
        andalso !conlluTokens = targetSents * 4
        andalso !conlluRefLen = targetSents * 4
        andalso !conlluHits = targetSents * 4
      val textOk =
        !streamedBytes >= targetBytes
        andalso !streamedWords > 0
        andalso !streamedMatched = !streamedWords
    in
      conlluOk andalso textOk
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "nlp-bomb-bound",
      checks = [
        ("tokenizer-bombs", testTokenizerBombs),
        ("sentencepiece-bombs", testSentencePieceBombs),
        ("pcre-backtrack-bomb", testPcreBacktrackBomb),
        ("hunspell-affix-bombs", testHunspellAffixBombs),
        ("hunspell-gz-bomb", testHunspellGzBomb),
        ("parse-sexpr-cky-bombs", testParseSexprAndCkyBombs),
        ("conllu-bombs", testConlluBombs),
        ("ssml-bombs", testSsmlBombs),
        ("gguf-bombs", testGgufBombs),
        ("speech-stft-bombs", testSpeechStftBombs),
        ("streaming-100k-conllu-and-50mb-text", testStreamingBoundedHeap)
      ]
    }
end

val () = NlpBombBound.main ()
