(* libraries: test/unit collections unicode binary nlp *)
(* Unit tests for lib/nlp Foundation: NlpError, NlpLimits, NlpSpan, NlpDoc, and NlpTrie (M3). *)
structure NlpFoundationTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = NlpError
  structure L = NlpLimits
  structure S = NlpSpan
  structure D = NlpDoc
  structure T = NlpTrie
  structure Sim = NlpSimilarity

  fun isErr cat (E.Error {category = c, ...}) = c = cat
    | isErr _ _ = false

  fun isSubscript Subscript = true
    | isSubscript _ = false

  fun testError () =
    let
      val cats = [
        (E.Syntax, "Syntax"),
        (E.Utf8, "Utf8"),
        (E.Format, "Format"),
        (E.Vocab, "Vocab"),
        (E.Regex, "Regex"),
        (E.Affix, "Affix"),
        (E.Model, "Model"),
        (E.LimitExceeded, "LimitExceeded"),
        (E.Convergence, "Convergence"),
        (E.Unsupported, "Unsupported")
      ]
      val pos0 = {
        byteOffset = IntInf.fromInt 12,
        bitOffset = 0,
        line = 3,
        column = 5
      }
      val infoNone = {category = E.Vocab, message = "unknown id", pos = NONE}
      val infoSome = {category = E.Syntax, message = "bad rule", pos = SOME pos0}
    in
      List.app (fn (c, name) =>
        check ("categoryToString " ^ name, E.categoryToString c = name)) cats;
      check ("format without pos", E.format infoNone = "Vocab: unknown id");
      check ("format with pos", E.format infoSome = "3:5: Syntax: bad rule");
      check ("exnToString Error", E.exnToString (E.Error infoSome) = "3:5: Syntax: bad rule");
      check ("exnToString Subscript", String.size (E.exnToString Subscript) > 0);
      raises ("fail raises Error", isErr E.Affix, fn () => E.fail (E.Affix, "bad affix"));
      raises ("failAt raises Error with pos",
        fn E.Error {category = E.Model, pos = SOME p, ...} => #line p = 3 andalso #column p = 5
         | _ => false,
        fn () => E.failAt (E.Model, "corrupt", pos0))
    end

  fun testLimits () =
    let
      val badMaxBytes : L.t = {
        maxInputBytes = 0,
        maxTokens = #maxTokens L.strict,
        maxVocabSize = #maxVocabSize L.strict,
        maxMerges = #maxMerges L.strict,
        maxAffixRules = #maxAffixRules L.strict,
        maxCompoundDepth = #maxCompoundDepth L.strict,
        maxSuggestions = #maxSuggestions L.strict,
        maxChartLen = #maxChartLen L.strict,
        maxBeamWidth = #maxBeamWidth L.strict,
        maxDecompressedBytes = #maxDecompressedBytes L.strict
      }
      val badChart : L.t = {
        maxInputBytes = #maxInputBytes L.strict,
        maxTokens = #maxTokens L.strict,
        maxVocabSize = #maxVocabSize L.strict,
        maxMerges = #maxMerges L.strict,
        maxAffixRules = #maxAffixRules L.strict,
        maxCompoundDepth = #maxCompoundDepth L.strict,
        maxSuggestions = #maxSuggestions L.strict,
        maxChartLen = ~1,
        maxBeamWidth = #maxBeamWidth L.strict,
        maxDecompressedBytes = #maxDecompressedBytes L.strict
      }
    in
      L.validate L.defaults;
      L.validate L.strict;
      check ("strict tighter than defaults",
        #maxInputBytes L.strict < #maxInputBytes L.defaults
        andalso #maxTokens L.strict < #maxTokens L.defaults
        andalso #maxDecompressedBytes L.strict < #maxDecompressedBytes L.defaults);
      L.checkCap ("tokens", 10, 0);
      L.checkCap ("tokens", 10, 10);
      raises ("validate rejects zero cap", isErr E.LimitExceeded, fn () => L.validate badMaxBytes);
      raises ("validate rejects negative cap", isErr E.LimitExceeded, fn () => L.validate badChart);
      raises ("checkCap rejects negative actual", isErr E.LimitExceeded, fn () => L.checkCap ("x", 10, ~1));
      raises ("checkCap rejects actual > cap", isErr E.LimitExceeded, fn () => L.checkCap ("x", 10, 11))
    end

  fun testSpanAndOffsetMap () =
    let
      (* "a" (1B,1C,1U16) + U+00E9 (2B,1C,1U16) + U+20AC (3B,1C,1U16) + U+1F600 (4B,1C,2U16) + "z" (1B,1C,1U16) *)
      val s = "a\195\169\226\130\172\240\159\152\128z"
      val om = S.buildOffsetMap s
      (* Multi-checkpoint string (> 200 scalars) mixing ASCII, astral emoji, \n, \r\n, \r *)
      val chunk = "ab\195\169\240\159\152\128\nXY\r\nZ\r"
      val longText = String.concat (List.tabulate (35, fn _ => chunk))
      val omLong = S.buildOffsetMap longText
      val nLong = String.size longText
      val omEmpty = S.buildOffsetMap ""

      fun checkLongOffsets (bOff, cOff, uOff, line, col) =
        if bOff >= nLong then
          (S.byteToChar (omLong, bOff) = cOff
           andalso S.charToByte (omLong, cOff) = bOff
           andalso S.byteToUtf16 (omLong, bOff) = uOff
           andalso S.utf16ToByte (omLong, uOff) = bOff
           andalso S.byteToLineCol (omLong, bOff) = {line = line, col = col})
        else
          let
            val okHere =
              S.byteToChar (omLong, bOff) = cOff
              andalso S.charToByte (omLong, cOff) = bOff
              andalso S.byteToUtf16 (omLong, bOff) = uOff
              andalso S.utf16ToByte (omLong, uOff) = bOff
              andalso S.byteToLineCol (omLong, bOff) = {line = line, col = col}
            val (cp, w) = Utf8.next (longText, bOff)
            val uStep = if cp >= 0x10000 then 2 else 1
            val (line', col') =
              if cp = 10 then (line + 1, 1)
              else if cp = 13 then
                if bOff + 1 < nLong andalso String.sub (longText, bOff + 1) = #"\n" then (line, col + 1)
                else (line + 1, 1)
              else (line, col + 1)
          in
            okHere andalso checkLongOffsets (bOff + w, cOff + 1, uOff + uStep, line', col')
          end
    in
      check ("empty offset map lengths are 0",
        S.byteLength omEmpty = 0 andalso S.charLength omEmpty = 0 andalso S.utf16Length omEmpty = 0
        andalso S.byteToLineCol (omEmpty, 0) = {line = 1, col = 1});
      check ("astral string byte/char/utf16 lengths",
        S.byteLength om = 11 andalso S.charLength om = 5 andalso S.utf16Length om = 6);
      check ("byteToChar across 1/2/3/4-byte UTF-8",
        S.byteToChar (om, 0) = 0
        andalso S.byteToChar (om, 1) = 1
        andalso S.byteToChar (om, 3) = 2
        andalso S.byteToChar (om, 6) = 3
        andalso S.byteToChar (om, 10) = 4
        andalso S.byteToChar (om, 11) = 5);
      check ("charToByte across 1/2/3/4-byte UTF-8",
        S.charToByte (om, 0) = 0
        andalso S.charToByte (om, 1) = 1
        andalso S.charToByte (om, 2) = 3
        andalso S.charToByte (om, 3) = 6
        andalso S.charToByte (om, 4) = 10
        andalso S.charToByte (om, 5) = 11);
      check ("byteToUtf16 and utf16ToByte surrogate pairs",
        S.byteToUtf16 (om, 6) = 3
        andalso S.byteToUtf16 (om, 10) = 5
        andalso S.byteToUtf16 (om, 11) = 6
        andalso S.utf16ToByte (om, 3) = 6
        andalso S.utf16ToByte (om, 4) = 6
        andalso S.utf16ToByte (om, 5) = 10
        andalso S.utf16ToByte (om, 6) = 11);
      check ("byteSpanToCharSpan and charSpanToByteSpan",
        let
          val bsp = S.byteSpan (6, 10)
          val csp = S.byteSpanToCharSpan (om, bsp)
        in
          csp = {startChar = 3, endChar = 4}
          andalso S.charSpanToByteSpan (om, csp) = bsp
          andalso S.slice (s, bsp) = "\240\159\152\128"
        end);
      check ("multi-checkpoint offset map matches linear scan at every scalar",
        checkLongOffsets (0, 0, 0, 1, 1));
      check ("byteToSourcePos constructs 1-based line/col and byteToSourceSpan preserves source",
        let
          val p = S.byteToSourcePos (omLong, 14)
          val lc = S.byteToLineCol (omLong, 14)
          val sp = S.byteToSourceSpan (omLong, SOME "foo.txt", S.byteSpan (14, 18))
        in
          #line p = #line lc andalso #column p = #col lc
          andalso IntInf.toInt (#byteOffset p) = 14
          andalso #source sp = SOME "foo.txt"
          andalso #line (#startPos sp) = #line lc
          andalso IntInf.toInt (#byteOffset (#endPos sp)) = 18
        end);
      raises ("invalid byteSpan negative", isErr E.Format, fn () => S.byteSpan (~1, 2));
      raises ("invalid byteSpan reversed", isErr E.Format, fn () => S.byteSpan (3, 2));
      raises ("invalid charSpan reversed", isErr E.Format, fn () => S.charSpan (4, 1));
      raises ("slice out of bounds", isSubscript, fn () => S.slice (s, {startByte = 8, endByte = 20}));
      raises ("byteToChar out of bounds", isSubscript, fn () => S.byteToChar (om, 12));
      raises ("charToByte out of bounds", isSubscript, fn () => S.charToByte (om, 6));
      raises ("utf16ToByte out of bounds", isSubscript, fn () => S.utf16ToByte (om, 7))
    end

  fun testDoc () =
    let
      val raw = "Hello world. Bye!"
      val t0 : D.token = {
        id = 1, form = "Hello", span = S.byteSpan (0, 5),
        lemma = SOME "hello", upos = SOME "INTJ", xpos = NONE,
        feats = [("Mood", "Ind")], head = SOME 0, deprel = SOME "root",
        spaceAfter = true
      }
      val t1 : D.token = {
        id = 2, form = "world", span = S.byteSpan (6, 11),
        lemma = SOME "world", upos = SOME "NOUN", xpos = NONE,
        feats = [], head = SOME 1, deprel = SOME "vocative",
        spaceAfter = false
      }
      val t2 : D.token = {
        id = 1, form = "Bye", span = S.byteSpan (13, 16),
        lemma = SOME "bye", upos = SOME "INTJ", xpos = NONE,
        feats = [], head = SOME 0, deprel = SOME "root",
        spaceAfter = false
      }
      val s0 : D.sentence = {startToken = 0, endToken = 2, span = S.byteSpan (0, 12)}
      val s1 : D.sentence = {startToken = 2, endToken = 3, span = S.byteSpan (13, 17)}
      val ent0 : D.entity = {
        label = "LOC", startToken = 1, endToken = 2,
        span = S.byteSpan (6, 11), score = 0.95
      }
      val d0 = D.empty raw
      val d1 = D.fromTokens {
        text = raw,
        tokens = Vector.fromList [t0, t1, t2],
        sentences = Vector.fromList [s0, s1]
      }
      val d2 =
        D.withProp ("split", "dev")
          (D.withProp ("source", "unit-test")
            (D.withEntities (Vector.fromList [ent0])
              (D.withLanguage "en" d1)))
    in
      check ("empty doc",
        D.text d0 = raw andalso Vector.length (D.tokens d0) = 0
        andalso Vector.length (D.sentences d0) = 0
        andalso Vector.length (D.entities d0) = 0
        andalso D.language d0 = NONE
        andalso D.props d0 = []);
      check ("doc annotations and sentenceTokens",
        D.language d2 = SOME "en"
        andalso Vector.length (D.tokens d2) = 3
        andalso Vector.length (D.sentences d2) = 2
        andalso Vector.length (D.entities d2) = 1
        andalso #label (Vector.sub (D.entities d2, 0)) = "LOC"
        andalso Vector.length (D.sentenceTokens (d2, 0)) = 2
        andalso #form (Vector.sub (D.sentenceTokens (d2, 1), 0)) = "Bye"
        andalso D.prop (d2, "source") = SOME "unit-test"
        andalso D.prop (d2, "missing") = NONE
        andalso D.props d2 = [("source", "unit-test"), ("split", "dev")]);
      raises ("sentenceTokens out of bounds", isSubscript, fn () => D.sentenceTokens (d2, 2));
      raises ("withTokens out of bounds span", isErr E.Format, fn () =>
        D.withTokens (Vector.fromList [{
          id = 1, form = "bad", span = S.byteSpan (0, 100),
          lemma = NONE, upos = NONE, xpos = NONE, feats = [],
          head = NONE, deprel = NONE, spaceAfter = false
        }]) d0);
      raises ("withTokens rejects shorter vector breaking sentence/entity bounds", isErr E.Format, fn () =>
        ignore (D.withTokens (Vector.fromList [t0]) d2));
      check ("withTokens succeeds when preserving sentence/entity bounds",
        Vector.length (D.tokens (D.withTokens (Vector.fromList [t0, t1, t2]) d2)) = 3);
      raises ("withSentences out of bounds token index", isErr E.Format, fn () =>
        D.withSentences (Vector.fromList [{startToken = 0, endToken = 5, span = S.byteSpan (0, 5)}]) d1);
      raises ("withEntities out of bounds token index", isErr E.Format, fn () =>
        D.withEntities (Vector.fromList [{
          label = "X", startToken = 2, endToken = 9, span = S.byteSpan (0, 1), score = 1.0
        }]) d1)
    end

  fun testDaTrie () =
    let
      val pairs = [
        ("", 0),
        ("a", 1),
        ("ab", 2),
        ("abc", 3),
        ("a\000b", 4),
        ("b", 5),
        ("ba", 6),
        ("caf\195\169", 7),
        ("a", 99)
      ]
      val trie = T.DaTrie.build pairs
      val emptyTrie = T.DaTrie.build []
      val blob = T.DaTrie.serialize trie
      val trie2 = T.DaTrie.deserialize L.defaults blob

      (* Build malicious binaries to verify bounds and acyclicity checks *)
      fun makeMalicious (len, cnt, pairsList) =
        let
          val buf = ByteBuf.new (12 + len * 8)
          val baseArr = Array.array (len, 0)
          val checkArr = Array.array (len, ~1)
        in
          List.app (fn (i, b, c) => (Array.update (baseArr, i, b); Array.update (checkArr, i, c))) pairsList;
          ByteBuf.pushFourcc (buf, "DAT1");
          ByteBuf.pushU32LE (buf, Word32.fromInt len);
          ByteBuf.pushU32LE (buf, Word32.fromInt cnt);
          Array.app (fn x => ByteBuf.pushU32LE (buf, Binary.int32ToWord32 (Int32.fromInt x))) baseArr;
          Array.app (fn x => ByteBuf.pushU32LE (buf, Binary.int32ToWord32 (Int32.fromInt x))) checkArr;
          ByteBuf.toVector buf
        end

      val bombHeader =
        let
          val buf = ByteBuf.new 12
        in
          ByteBuf.pushFourcc (buf, "DAT1");
          ByteBuf.pushU32LE (buf, Word32.fromInt 100000000);
          ByteBuf.pushU32LE (buf, Word32.fromInt 1);
          ByteBuf.toVector buf
        end

      val badMagic = Byte.stringToBytes "BAD1\001\000\000\000\000\000\000\000\000\000\000\000\000\000\000\000"
      (* Cycle: slot 2 points to 3 with base[3] = 1 (2 = 1 + 1), slot 3 points to 2 with base[2] = 2 (3 = 2 + 1) *)
      val cyclicBlob = makeMalicious (4, 0, [(0, 1, 0), (1, 0, ~1), (2, 2, 3), (3, 1, 2)])
      val oobCheckBlob = makeMalicious (3, 0, [(0, 1, 0), (1, 1, 99), (2, ~1, ~1)])
      val densePairs = List.tabulate (1500, fn i => ("word_" ^ Int.toString i, i))
      val denseTrie = T.DaTrie.build densePairs
      val denseRt = T.DaTrie.deserialize L.defaults (T.DaTrie.serialize denseTrie)
      val badLim : L.t = {
        maxInputBytes = 0,
        maxTokens = #maxTokens L.strict,
        maxVocabSize = #maxVocabSize L.strict,
        maxMerges = #maxMerges L.strict,
        maxAffixRules = #maxAffixRules L.strict,
        maxCompoundDepth = #maxCompoundDepth L.strict,
        maxSuggestions = #maxSuggestions L.strict,
        maxChartLen = #maxChartLen L.strict,
        maxBeamWidth = #maxBeamWidth L.strict,
        maxDecompressedBytes = #maxDecompressedBytes L.strict
      }
    in
      check ("empty DaTrie lookup returns NONE",
        T.DaTrie.size emptyTrie = 0 andalso T.DaTrie.lookup (emptyTrie, "a") = NONE);
      check ("DaTrie size deduplicates keys keeping last",
        T.DaTrie.size trie = 8 andalso T.DaTrie.lookup (trie, "a") = SOME 99);
      check ("DaTrie lookup hits all keys including empty, null-byte, UTF-8",
        T.DaTrie.lookup (trie, "") = SOME 0
        andalso T.DaTrie.lookup (trie, "ab") = SOME 2
        andalso T.DaTrie.lookup (trie, "abc") = SOME 3
        andalso T.DaTrie.lookup (trie, "a\000b") = SOME 4
        andalso T.DaTrie.lookup (trie, "caf\195\169") = SOME 7
        andalso T.DaTrie.lookup (trie, "abcd") = NONE
        andalso T.DaTrie.lookup (trie, "z") = NONE);
      check ("DaTrie commonPrefixSearch returns ascending lengths",
        T.DaTrie.commonPrefixSearch (trie, "abcd", 0) = [(0, 0), (1, 99), (2, 2), (3, 3)]
        andalso T.DaTrie.commonPrefixSearch (trie, "xba", 1) = [(0, 0), (1, 5), (2, 6)]);
      check ("DaTrie serialize/deserialize round-trip",
        T.DaTrie.size trie2 = T.DaTrie.size trie
        andalso T.DaTrie.lookup (trie2, "abc") = SOME 3
        andalso T.DaTrie.lookup (trie2, "caf\195\169") = SOME 7
        andalso T.DaTrie.commonPrefixSearch (trie2, "abcd", 0) = [(0, 0), (1, 99), (2, 2), (3, 3)]);
      raises ("DaTrie rejects negative value", isErr E.Format, fn () => T.DaTrie.build [("x", ~1)]);
      raises ("DaTrie commonPrefixSearch Subscript", isSubscript, fn () =>
        T.DaTrie.commonPrefixSearch (trie, "abc", 4));
      raises ("DaTrie deserialize rejects truncated", isErr E.Format, fn () =>
        T.DaTrie.deserialize L.defaults (Byte.stringToBytes "DAT1"));
      raises ("DaTrie deserialize rejects bad magic", isErr E.Format, fn () =>
        T.DaTrie.deserialize L.defaults badMagic);
      raises ("DaTrie deserialize rejects allocation bomb header", isErr E.LimitExceeded, fn () =>
        T.DaTrie.deserialize L.defaults bombHeader);
      raises ("DaTrie deserialize rejects cyclic check pointers", isErr E.Format, fn () =>
        T.DaTrie.deserialize L.defaults cyclicBlob);
      raises ("DaTrie deserialize rejects out-of-bounds check pointers", isErr E.Format, fn () =>
        T.DaTrie.deserialize L.defaults oobCheckBlob);
      raises ("DaTrie deserialize validates limits", isErr E.LimitExceeded, fn () =>
        T.DaTrie.deserialize badLim blob);
      check ("DaTrie builds and round-trips 1500 keys accurately",
        T.DaTrie.size denseRt = 1500
        andalso List.all (fn (k, v) => T.DaTrie.lookup (denseRt, k) = SOME v) densePairs);
      (case Int.precision of
         SOME p =>
           if p > 32 then
             let val over32 = Int32.toInt (valOf Int32.maxInt) + 1
             in
               raises ("DaTrie serialize rejects >32-bit value with Format", isErr E.Format, fn () =>
                 ignore (T.DaTrie.serialize (T.DaTrie.build [("big", over32)])))
             end
           else ()
       | NONE => ())
    end

  fun testAhoCorasick () =
    let
      val acEmpty = T.AhoCorasick.build []
      val ac = T.AhoCorasick.build ["he", "she", "hers", "his"]
      val acOverlap = T.AhoCorasick.buildWithIds [("ab", 10), ("bcdef", 20), ("a", 30), ("abc", 40)]
      val allUshers = T.AhoCorasick.searchAll (ac, "ushers")
      val llUshers = T.AhoCorasick.searchLeftmostLongest (ac, "ushers")
      val llOverlap = T.AhoCorasick.searchLeftmostLongest (acOverlap, "abcdef")
      val llPrefix = T.AhoCorasick.searchLeftmostLongest (acOverlap, "abc")
    in
      check ("empty AhoCorasick matches nothing",
        T.AhoCorasick.patternCount acEmpty = 0
        andalso T.AhoCorasick.searchAll (acEmpty, "abc") = []
        andalso T.AhoCorasick.searchLeftmostLongest (acEmpty, "abc") = []);
      check ("searchAll finds overlapping she, he, hers",
        allUshers = [
          {patternId = 1, startByte = 1, endByte = 4},
          {patternId = 0, startByte = 2, endByte = 4},
          {patternId = 2, startByte = 2, endByte = 6}
        ]);
      check ("searchLeftmostLongest prefers earliest start over later longer match",
        llUshers = [{patternId = 1, startByte = 1, endByte = 4}]
        andalso llOverlap = [{patternId = 40, startByte = 0, endByte = 3}]
        andalso llPrefix = [{patternId = 40, startByte = 0, endByte = 3}]);
      raises ("AhoCorasick rejects empty pattern", isErr E.Format, fn () =>
        T.AhoCorasick.build ["ok", ""])
    end

  fun bruteSa (s : string) : int vector =
    let
      val n = String.size s
      val indices = List.tabulate (n, fn i => i)
      val sorted =
        ListSort.sort
          (fn (i, j) =>
            String.compare (String.extract (s, i, NONE), String.extract (s, j, NONE)))
          indices
    in
      Vector.fromList sorted
    end

  fun bruteLcp (s : string, saVec : int vector) : int vector =
    let
      val n = String.size s
      fun common (i, j, d) =
        if i + d < n andalso j + d < n andalso String.sub (s, i + d) = String.sub (s, j + d) then
          common (i, j, d + 1)
        else d
    in
      Vector.tabulate (n, fn r =>
        if r = 0 then 0
        else common (Vector.sub (saVec, r - 1), Vector.sub (saVec, r), 0))
    end

  fun testSuffixArray () =
    let
      val samples = [
        "",
        "a",
        "aa",
        "ab",
        "ba",
        "aaaaaa",
        "banana",
        "mississippi",
        "abracadabra",
        "ababababab",
        "mmiissiissiippii",
        "the quick brown fox jumps over the lazy dog and the quick brown fox",
        "caf\195\169\240\159\152\128caf\195\169\240\159\152\128"
      ]
      val saNeg = T.SuffixArray.build (Vector.fromList [1000000, ~5, 1000000, ~5, 0])
      val freqBanana = T.SuffixArray.frequentUtf8Substrings
        ("banana", {minLen = 2, maxLen = 4, minFreq = 2, maxResults = 10})
      val freqUtf8 = T.SuffixArray.frequentUtf8Substrings
        ("caf\195\169_caf\195\169_\240\159\152\128\240\159\152\128",
         {minLen = 2, maxLen = 4, minFreq = 2, maxResults = 10})
      val freqRuns = T.SuffixArray.frequentUtf8Substrings
        ("aaaaabaaaa", {minLen = 2, maxLen = 4, minFreq = 2, maxResults = 10})
    in
      List.app (fn s =>
        let
          val idx = T.SuffixArray.fromString s
          val saGot = T.SuffixArray.sa idx
          val lcpGot = T.SuffixArray.lcp idx
          val saExp = bruteSa s
          val lcpExp = bruteLcp (s, saExp)
        in
          check ("SA-IS matches brute-force for \"" ^ s ^ "\"",
            saGot = saExp andalso lcpGot = lcpExp)
        end) samples;
      check ("SuffixArray build handles negative and large ints",
        T.SuffixArray.sa saNeg = Vector.fromList [3, 1, 4, 2, 0]
        andalso T.SuffixArray.lcp saNeg = Vector.fromList [0, 1, 0, 0, 2]);
      check ("frequentUtf8Substrings finds repeated 'ana' and 'na' in banana",
        List.exists (fn (sub, f) => sub = "ana" andalso f = 2) freqBanana);
      check ("frequentUtf8Substrings preserves UTF-8 multi-byte boundaries",
        List.all (fn (sub, _) => Utf8.isValid sub) freqUtf8
        andalso List.exists (fn (sub, f) => sub = "caf\195\169" andalso f = 2) freqUtf8);
      check ("frequentUtf8Substrings retains maximum frequency across LCP intervals",
        List.exists (fn (sub, f) => sub = "aa" andalso f = 7) freqRuns
        andalso List.exists (fn (sub, f) => sub = "aaa" andalso f = 5) freqRuns);
      raises ("frequentSubstrings rejects invalid bounds", isErr E.Format, fn () =>
        T.SuffixArray.frequentSubstrings (saNeg, {minLen = 0, maxLen = 2, minFreq = 2, maxResults = 5}))
    end

  fun testSimilarityRegressions () =
    let
      val longStr = CharVector.tabulate (1100, fn i => Char.chr (97 + i mod 26))
      val longStr2 = longStr ^ "z"
      val nan = 0.0 / 0.0
      val cosSame = Sim.ngramCosine 2 ("abababababab", "abababababab")
    in
      check ("osa is symmetric on asymmetric lengths",
        Sim.osa ("a", "abcdef") = 5 andalso Sim.osa ("abcdef", "a") = 5);
      raises ("damerauLevenshtein rejects quadratic DP cell bomb", isErr E.LimitExceeded, fn () =>
        ignore (Sim.damerauLevenshtein (longStr, longStr2)));
      raises ("editAlignment rejects quadratic DP cell bomb", isErr E.LimitExceeded, fn () =>
        ignore (Sim.editAlignment (longStr, longStr2)));
      raises ("jaroWinklerWith rejects NaN prefixScale", isErr E.Format, fn () =>
        ignore (Sim.jaroWinklerWith {prefixScale = nan, boostThreshold = 0.7} ("abc", "abd")));
      raises ("jaroWinklerWith rejects posInf prefixScale", isErr E.Format, fn () =>
        ignore (Sim.jaroWinklerWith {prefixScale = Real.posInf, boostThreshold = 0.7} ("abc", "abd")));
      raises ("jaroWinklerWith rejects NaN boostThreshold", isErr E.Format, fn () =>
        ignore (Sim.jaroWinklerWith {prefixScale = 0.1, boostThreshold = nan} ("abc", "abd")));
      check ("ngramCosine stays clamped in [0.0, 1.0]",
        cosSame >= 0.0 andalso cosSame <= 1.0);
      check ("nysiis drops trailing H after vowel (Sarah = Sara = SAR)",
        Sim.nysiis "Sarah" = "SAR" andalso Sim.nysiis "Sarah" = Sim.nysiis "Sara");
      check ("metaphone treats trailing GH as silent (high = H)",
        Sim.metaphone "high" = "H");
      check ("doubleMetaphone preserves interior spaces for multi-word rules (San Jose)",
        Sim.doubleMetaphone "San Jose" = ("SNHS", ""))
    end

  val tests =
    Test.describe "nlp/foundation"
      [Test.it "error" testError,
       Test.it "limits" testLimits,
       Test.it "span-offset-map" testSpanAndOffsetMap,
       Test.it "doc" testDoc,
       Test.it "da-trie" testDaTrie,
       Test.it "aho-corasick" testAhoCorasick,
       Test.it "suffix-array-sais" testSuffixArray,
       Test.it "similarity-regressions" testSimilarityRegressions]
end

structure NlpFoundationMain = Main (struct val name = "nlp/foundation" val tests = NlpFoundationTests.tests end)
val () = NlpFoundationMain.main ()
