(* libraries: test/unit test/property collections unicode binary regex json nlp nlp/tokenizers *)
(* QuickCheck property tests for lib/nlp invariants (M18a). *)
structure NlpPropsTests =
struct
  val check = Expect.that
  structure L = NlpLimits
  structure S = NlpSpan
  structure T = NlpTrie
  structure B = BpeTokenizer
  structure TK = Tokenizer
  structure SP = SentencePiece
  structure TT = Tiktoken
  structure Sim = NlpSimilarity
  structure C = NlpCorpus
  structure Tag = NlpTag
  structure P = NlpParse
  structure E = NlpEval

  val cfg : Check.config = {
    tests = 35,
    maxSize = 14,
    maxDiscards = 100,
    maxShrinks = 20,
    seed = SOME (0w20261222 : Word64.word),
    exhaustiveBelow = 0,
    smallScope = 8
  }

  fun approxEq (eps : real) (a : real, b : real) : bool =
    Real.abs (a - b) <= eps

  fun vecToList (v : 'a vector) : 'a list =
    Vector.foldr op:: [] v

  (* ---- Shared UTF-8 and domain generators ---- *)

  val utf8Pieces : string vector = Vector.fromList [
    "a", "b", "c", " ", "\n", "\r\n",
    "\195\169",          (* U+00E9, 2-byte UTF-8, 1 UTF-16 *)
    "\206\177",          (* U+03B1, 2-byte UTF-8, 1 UTF-16 *)
    "\226\130\172",      (* U+20AC, 3-byte UTF-8, 1 UTF-16 *)
    "\228\184\173",      (* U+4E2D, 3-byte UTF-8, 1 UTF-16 *)
    "\240\159\152\128",  (* U+1F600, 4-byte UTF-8, 2 UTF-16 *)
    "\240\159\154\128"   (* U+1F680, 4-byte UTF-8, 2 UTF-16 *)
  ]

  val wordPieces : string vector = Vector.fromList [
    "a", "b", "c", "ab", "bc",
    "\195\169",          (* U+00E9 *)
    "\226\130\172",      (* U+20AC *)
    "\240\159\152\128"   (* U+1F600 *)
  ]

  val genUtf8String : string Gen.gen =
    Gen.map String.concat
      (Gen.listOf (Gen.intRange (0, 24)) (Gen.elements utf8Pieces))

  val genNonEmptyUtf8String : string Gen.gen =
    Gen.map String.concat
      (Gen.listOf (Gen.intRange (1, 16)) (Gen.elements wordPieces))

  val arbUtf8String : string Arb.arb = {
    gen = genUtf8String,
    co = Co.int o String.size,
    show = fn s => "\"" ^ String.toString s ^ "\"",
    eq = SOME (op =)
  }

  val smallSyms : string vector = Vector.fromList [
    "a", "b", "c", "d", "\195\169", "\240\159\152\128"
  ]

  fun genSmallToken (lo : int, hi : int) : string Gen.gen =
    Gen.map String.concat (Gen.listOf (Gen.intRange (lo, hi)) (Gen.elements smallSyms))

  (* ---- 1. NlpSpan.OffsetMap properties ---- *)

  fun propOffsetMapRoundtripAndMonotonic () =
    let
      val genSpanString : string Gen.gen =
        Gen.frequency [
          (4, genUtf8String),
          (* Exercise multi-checkpoint strings (> 128 scalars) *)
          (1, Gen.map String.concat
                (Gen.listOf (Gen.intRange (40, 80)) (Gen.elements utf8Pieces)))
        ]
      val arbS : string Arb.arb = {
        gen = genSpanString,
        co = Co.int o String.size,
        show = fn s => "len=" ^ Int.toString (String.size s),
        eq = SOME (op =)
      }
      fun checkOne s =
        let
          val om = S.buildOffsetMap s
          val nBytes = S.byteLength om
          val nChars = S.charLength om
          val nU16 = S.utf16Length om
          fun checkChars (c, prevB, prevU) =
            if c > nChars then true
            else
              let
                val b = S.charToByte (om, c)
                val c' = S.byteToChar (om, b)
                val u = S.byteToUtf16 (om, b)
                val b' = S.utf16ToByte (om, u)
                val monoOk =
                  if c = 0 then b = 0 andalso u = 0
                  else b > prevB andalso u > prevU
                       andalso S.byteToChar (om, b) > S.byteToChar (om, prevB)
                val interiorOk =
                  if c = 0 then true
                  else
                    let
                      fun scan k =
                        if k >= b then true
                        else S.byteToChar (om, k) = c - 1
                             andalso S.byteToUtf16 (om, k) = prevU
                             andalso scan (k + 1)
                    in
                      scan (prevB + 1)
                    end
              in
                b >= 0 andalso b <= nBytes
                andalso c' = c andalso b' = b
                andalso monoOk andalso interiorOk
                andalso checkChars (c + 1, b, u)
              end
          val spanRoundOk =
            if nChars = 0 then
              S.byteSpanToCharSpan (om, S.byteSpan (0, 0)) = S.charSpan (0, 0)
              andalso S.charSpanToByteSpan (om, S.charSpan (0, 0)) = S.byteSpan (0, 0)
            else
              let
                val cLo = nChars div 3
                val cHi = Int.max (cLo, (2 * nChars) div 3)
                val cs = S.charSpan (cLo, cHi)
                val bs = S.charSpanToByteSpan (om, cs)
                val cs' = S.byteSpanToCharSpan (om, bs)
              in
                cs' = cs
                andalso S.slice (s, bs) =
                        String.substring (s, #startByte bs, #endByte bs - #startByte bs)
              end
        in
          nBytes = String.size s
          andalso nU16 >= nChars
          andalso S.charToByte (om, nChars) = nBytes
          andalso S.utf16ToByte (om, nU16) = nBytes
          andalso checkChars (0, ~1, ~1)
          andalso spanRoundOk
        end
    in
      check ("NlpSpan.OffsetMap byte/char/utf16 round-trip & monotonicity",
        Check.passed (Check.check cfg "offsetmap-roundtrip-mono"
          (Prop.forAll arbS (Prop.holds o checkOne))))
    end

  (* ---- 2. NlpTrie (DaTrie, AhoCorasick, SuffixArray) properties ---- *)

  fun propDaTrieRoundtrip () =
    let
      val genPair = Gen.pair (genSmallToken (1, 5), Gen.intRange (0, 5000))
      val genCase = Gen.triple (
        Gen.listOf (Gen.intRange (0, 20)) genPair,
        Gen.listOf (Gen.intRange (1, 6)) (genSmallToken (1, 6)),
        genSmallToken (0, 8)
      )
      val arbCase = {
        gen = genCase,
        co = Co.int o (fn (ps, _, _) => List.length ps),
        show = fn (ps, _, q) =>
          "pairs=" ^ Int.toString (List.length ps) ^ " q=" ^ String.toString q,
        eq = NONE
      }
      fun checkCase (pairs, extraProbes, query) =
        let
          val refMap =
            List.foldl (fn ((k, v), m) => StringMap.insert (m, k, v)) StringMap.empty pairs
          val tr = T.DaTrie.build pairs
          val raw = T.DaTrie.serialize tr
          val tr2 = T.DaTrie.deserialize L.defaults raw
          val allKeys = List.map #1 pairs @ extraProbes
          val lookupOk =
            T.DaTrie.size tr = StringMap.size refMap
            andalso T.DaTrie.size tr2 = T.DaTrie.size tr
            andalso List.all (fn k =>
              let val exp = StringMap.find (refMap, k)
              in
                T.DaTrie.lookup (tr, k) = exp
                andalso T.DaTrie.lookup (tr2, k) = exp
              end) allKeys
          val cps = T.DaTrie.commonPrefixSearch (tr2, query, 0)
          val expectedCps =
            let
              val n = String.size query
              fun loop (l, acc) =
                if l > n then List.rev acc
                else
                  let val sub = String.substring (query, 0, l)
                  in
                    case StringMap.find (refMap, sub) of
                      SOME v => loop (l + 1, (l, v) :: acc)
                    | NONE => loop (l + 1, acc)
                  end
            in
              loop (0, [])
            end
        in
          lookupOk andalso cps = expectedCps
        end
    in
      check ("NlpTrie.DaTrie build/lookup/serialize/deserialize round-trip",
        Check.passed (Check.check cfg "datrie-roundtrip"
          (Prop.forAll arbCase (Prop.holds o checkCase))))
    end

  fun propAhoCorasickVsNaive () =
    let
      val genCase = Gen.pair (
        Gen.listOf (Gen.intRange (0, 6)) (genSmallToken (1, 4)),
        genSmallToken (0, 20)
      )
      val arbCase = {
        gen = genCase,
        co = Co.int o (fn (ps, h) => List.length ps + String.size h),
        show = fn (ps, h) =>
          "pats=" ^ Int.toString (List.length ps) ^ " hay=" ^ String.toString h,
        eq = NONE
      }
      fun naiveSearchAll (pats : string list, hay : string) : T.AhoCorasick.match_item list =
        let
          val hn = String.size hay
          fun addPat (pid, pat, acc) =
            let
              val pn = String.size pat
              fun scan (i, out) =
                if i + pn > hn then out
                else if String.substring (hay, i, pn) = pat then
                  scan (i + 1, {patternId = pid, startByte = i, endByte = i + pn} :: out)
                else
                  scan (i + 1, out)
            in
              scan (0, acc)
            end
          fun collect (_, [], acc) = acc
            | collect (pid, p :: ps, acc) = collect (pid + 1, ps, addPat (pid, p, acc))
          val raw = collect (0, pats, [])
          fun cmp (a : T.AhoCorasick.match_item, b : T.AhoCorasick.match_item) =
            case Int.compare (#endByte a, #endByte b) of
              EQUAL =>
                (case Int.compare (#startByte a, #startByte b) of
                   EQUAL => Int.compare (#patternId a, #patternId b)
                 | ord => ord)
            | ord => ord
        in
          ListSort.sort cmp raw
        end
      fun checkCase (pats, hay) =
        let
          val ac = T.AhoCorasick.build pats
        in
          T.AhoCorasick.searchAll (ac, hay) = naiveSearchAll (pats, hay)
        end
    in
      check ("NlpTrie.AhoCorasick matches naive substring scan",
        Check.passed (Check.check cfg "ac-vs-naive"
          (Prop.forAll arbCase (Prop.holds o checkCase))))
    end

  fun propSuffixArrayInvariants () =
    let
      val genSaInput = Gen.map String.concat
        (Gen.listOf (Gen.intRange (0, 28)) (Gen.elements smallSyms))
      val arbSa = {
        gen = genSaInput,
        co = Co.int o String.size,
        show = fn s => "\"" ^ String.toString s ^ "\"",
        eq = SOME (op =)
      }
      fun checkOne s =
        let
          val idx = T.SuffixArray.fromString s
          val sa = T.SuffixArray.sa idx
          val lcp = T.SuffixArray.lcp idx
          val n = String.size s
          val seen = Array.array (n, false)
          fun permOk i =
            if i >= n then true
            else
              let val pos = Vector.sub (sa, i)
              in
                pos >= 0 andalso pos < n
                andalso not (Array.sub (seen, pos))
                andalso (Array.update (seen, pos, true); permOk (i + 1))
              end
          fun commonPrefixBytes (aOff, bOff, k) =
            if aOff + k >= n orelse bOff + k >= n then k
            else if String.sub (s, aOff + k) = String.sub (s, bOff + k) then
              commonPrefixBytes (aOff, bOff, k + 1)
            else k
          fun sortedAndLcpOk i =
            if i >= n then true
            else
              let
                val p0 = Vector.sub (sa, i - 1)
                val p1 = Vector.sub (sa, i)
                val suf0 = String.extract (s, p0, NONE)
                val suf1 = String.extract (s, p1, NONE)
                val exactLcp = commonPrefixBytes (p0, p1, 0)
              in
                suf0 < suf1
                andalso Vector.sub (lcp, i) = exactLcp
                andalso sortedAndLcpOk (i + 1)
              end
        in
          T.SuffixArray.length idx = n
          andalso Vector.length sa = n
          andalso Vector.length lcp = n
          andalso permOk 0
          andalso (n = 0 orelse (Vector.sub (lcp, 0) = 0 andalso sortedAndLcpOk 1))
        end
    in
      check ("NlpTrie.SuffixArray sorted suffixes and exact Kasai LCP",
        Check.passed (Check.check cfg "suffix-array-lcp"
          (Prop.forAll arbSa (Prop.holds o checkOne))))
    end

  (* ---- 3. Tokenizers (BpeTokenizer, Tokenizer, SentencePiece, Tiktoken) ---- *)

  fun buildByteLevelBpeModel () : B.bpe_model =
    let
      val base = Vector.foldr (fn ((_, tok), acc) => tok :: acc) [] (B.bytesToUnicode ())
      val merges = [
        ("a", "b"),
        ("ab", "c"),
        ("\196\160", "a"),
        ("\196\160a", "b")
      ]
      val extra = ["ab", "abc", "\196\160a", "\196\160ab"]
      val allToks = base @ extra
      fun indexList (_, []) = []
        | indexList (i, x :: xs) = (x, i) :: indexList (i + 1, xs)
    in
      B.newBpe L.defaults {
        vocab = indexList (0, allToks),
        merges = merges,
        unkToken = NONE,
        continuingSubwordPrefix = NONE,
        endOfWordSuffix = NONE,
        fuseUnk = false,
        byteFallback = false,
        dropout = NONE,
        ignoreMerges = false
      }
    end

  fun spansOrderedAndNonOverlapping (limitBytes : int) (spans : {startByte : int, endByte : int} list) : bool =
    let
      fun loop (_, []) = true
        | loop (prevEnd, {startByte, endByte} :: rest) =
            startByte >= prevEnd
            andalso startByte <= endByte
            andalso endByte <= limitBytes
            andalso loop (endByte, rest)
    in
      loop (0, spans)
    end

  fun spansMonotonicScalarAligned (limitBytes : int) (spans : {startByte : int, endByte : int} list) : bool =
    let
      fun loop (_, _, []) = true
        | loop (prevStart, prevEnd, {startByte, endByte} :: rest) =
            startByte >= 0
            andalso startByte <= endByte
            andalso endByte <= limitBytes
            andalso (startByte >= prevEnd
                     orelse (startByte = prevStart andalso endByte = prevEnd))
            andalso loop (startByte, endByte, rest)
    in
      loop (0, 0, spans)
    end

  fun propBpeAndTokenizerRoundtrip () =
    let
      val bpe = buildByteLevelBpeModel ()
      val hfTok = TK.fromParts L.defaults {
        normalizer = NONE,
        preTokenizer = SOME (TK.PreByteLevel {addPrefixSpace = false, trimOffsets = false, useRegex = true}),
        model = TK.ModelBpe bpe,
        postProcessor = NONE,
        decoder = SOME TK.DecByteLevel,
        addedTokens = [],
        truncation = NONE,
        padding = NONE
      }
      fun checkOne s =
        let
          val bl = B.byteLevelEncode s
          val blDec = B.byteLevelDecode bl
          val bpeIds = B.encodeBpe bpe bl
          val bpeDec = B.byteLevelDecode (B.decodeBpe bpe bpeIds)
          val bpeSpans = B.encodeBpeWithOffsets bpe bl
          val bpeSpansOk =
            List.map #id bpeSpans = bpeIds
            andalso spansOrderedAndNonOverlapping (String.size bl)
                      (List.map (fn sp => {startByte = #startByte sp, endByte = #endByte sp}) bpeSpans)
            andalso String.concat (List.map (fn sp =>
                      String.substring (bl, #startByte sp, #endByte sp - #startByte sp)) bpeSpans) = bl

          val enc = TK.encode (hfTok, TK.defaultEncodeOptions) s
          val hfIds = vecToList (TK.ids enc)
          val hfDec = TK.decode (hfTok, {skipSpecialTokens = true}) hfIds
          val hfOffs = vecToList (TK.offsets enc)
          val hfSpansOk =
            Vector.length (TK.ids enc) = Vector.length (TK.offsets enc)
            andalso spansMonotonicScalarAligned (String.size s) hfOffs
        in
          blDec = s andalso bpeDec = s andalso bpeSpansOk
          andalso hfDec = s andalso hfSpansOk
        end
    in
      check ("BpeTokenizer & Tokenizer encode/decode round-trip & ordered spans",
        Check.passed (Check.check cfg "bpe-tokenizer-roundtrip"
          (Prop.forAll arbUtf8String (Prop.holds o checkOne))))
    end

  fun propSentencePieceRoundtrip () =
    let
      val spCorpus = [
        "alpha beta gamma alpha",
        "beta delta \195\169 \226\130\172 \240\159\152\128",
        "alpha delta gamma \195\169 \226\130\172 \240\159\152\128"
      ]
      val sp = SP.trainUnigram {
        vocabSize = 48,
        seedMultiplier = 4,
        shrinkingFactor = 0.75,
        numSubIterations = 2,
        characterCoverage = 1.0,
        unkToken = "<unk>",
        specialTokens = ["<s>", "</s>"]
      } spCorpus
      val spBytes = SP.toModelBytes sp
      val sp2 = SP.fromModelBytes L.defaults spBytes
      val spTok = SP.toTokenizer sp2
      val words = Vector.fromList [
        "alpha", "beta", "gamma", "delta",
        "\195\169", "\226\130\172", "\240\159\152\128"
      ]
      val genSpText =
        Gen.map (String.concatWith " ")
          (Gen.listOf (Gen.intRange (1, 8)) (Gen.elements words))
      val arbSpText : string Arb.arb = {
        gen = genSpText,
        co = Co.int o String.size,
        show = fn s => "\"" ^ String.toString s ^ "\"",
        eq = SOME (op =)
      }
      fun checkOne s =
        let
          val ids1 = SP.encodeIds sp s
          val ids2 = SP.encodeIds sp2 s
          val dec1 = SP.decodeIds sp ids1
          val dec2 = SP.decodeIds sp2 ids2
          val sampIds = SP.encodeSample sp2 {nbestSize = 0, alpha = 0.5, seed = 0w42} s
          val decSamp = SP.decodeIds sp2 sampIds
          val enc = TK.encode (spTok, {addSpecialTokens = false, truncation = NONE, padding = NONE}) s
          val hfDec = TK.decode (spTok, {skipSpecialTokens = true}) (vecToList (TK.ids enc))
          val hfOffs = vecToList (TK.offsets enc)
        in
          SP.vocabSize sp2 = SP.vocabSize sp
          andalso SP.modelType sp2 = SP.modelType sp
          andalso ids1 = ids2
          andalso dec1 = s andalso dec2 = s andalso decSamp = s
          andalso hfDec = s
          andalso spansOrderedAndNonOverlapping (String.size s) hfOffs
        end
    in
      check ("SentencePiece protobuf round-trip, encode/decode & Tokenizer spans",
        Check.passed (Check.check cfg "sentencepiece-roundtrip"
          (Prop.forAll arbSpText (Prop.holds o checkOne))))
    end

  fun base64EncodeBytes (bs : Word8Vector.vector) : string =
    let
      val alpha = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
      fun ch i = String.sub (alpha, i)
      val n = Word8Vector.length bs
      val buf = CharBuf.new (((n + 2) div 3) * 4)
      fun bAt i = Word8.toInt (Word8Vector.sub (bs, i))
      fun loop i =
        if i >= n then ()
        else
          let
            val b0 = bAt i
            val has1 = i + 1 < n
            val has2 = i + 2 < n
            val b1 = if has1 then bAt (i + 1) else 0
            val b2 = if has2 then bAt (i + 2) else 0
            val c0 = b0 div 4
            val c1 = ((b0 mod 4) * 16) + (b1 div 16)
            val c2 = ((b1 mod 16) * 4) + (b2 div 64)
            val c3 = b2 mod 64
          in
            CharBuf.pushChar (buf, ch c0);
            CharBuf.pushChar (buf, ch c1);
            CharBuf.pushChar (buf, if has1 then ch c2 else #"=");
            CharBuf.pushChar (buf, if has2 then ch c3 else #"=");
            loop (i + 3)
          end
    in
      loop 0;
      CharBuf.toString buf
    end

  fun build256TiktokenRankString (extras : string list) : string =
    let
      val buf = CharBuf.new 4096
      fun addByte b =
        (CharBuf.pushString (buf, base64EncodeBytes (Word8Vector.fromList [Word8.fromInt b]));
         CharBuf.pushChar (buf, #" ");
         CharBuf.pushString (buf, Int.toString b);
         CharBuf.pushChar (buf, #"\n"))
      fun loopB b = if b >= 256 then () else (addByte b; loopB (b + 1))
      fun loopE ([], _) = ()
        | loopE (s :: ss, r) =
            (CharBuf.pushString (buf, base64EncodeBytes (Byte.stringToBytes s));
             CharBuf.pushChar (buf, #" ");
             CharBuf.pushString (buf, Int.toString r);
             CharBuf.pushChar (buf, #"\n");
             loopE (ss, r + 1))
    in
      loopB 0;
      loopE (extras, 256);
      CharBuf.toString buf
    end

  fun propTiktokenRoundtrip () =
    let
      val rankStr = build256TiktokenRankString ["ab", "abc", " a", "\195\169"]
      val tk = TT.fromRankString {
        limits = L.defaults,
        pattern = TT.presetPattern TT.Cl100kBase,
        specialTokens = [("<|endoftext|>", 100257)]
      } rankStr
      val tk2 = TT.fromRankString {
        limits = L.defaults,
        pattern = TT.presetPattern TT.Cl100kBase,
        specialTokens = [("<|endoftext|>", 100257)]
      } (TT.toRankString tk)
      fun checkOne s =
        let
          val ids = TT.encodeOrdinary tk s
          val ids2 = TT.encodeOrdinary tk2 s
          val dec = TT.decode tk ids
          val decBytes = TT.decodeBytes tk ids
          val offs = TT.encodeWithOffsets tk s
          val spans = Vector.foldr (fn ((_, sp), acc) => sp :: acc) [] offs
          val joined =
            String.concat (List.map (fn sp => S.slice (s, sp)) spans)
        in
          TT.vocabSize tk2 = TT.vocabSize tk
          andalso ids = ids2
          andalso dec = s
          andalso decBytes = Byte.stringToBytes s
          andalso Vector.length offs = Vector.length ids
          andalso spansOrderedAndNonOverlapping (String.size s) spans
          andalso joined = s
        end
    in
      check ("Tiktoken encode/decode round-trip & ordered full-coverage byte spans",
        Check.passed (Check.check cfg "tiktoken-roundtrip"
          (Prop.forAll arbUtf8String (Prop.holds o checkOne))))
    end

  (* ---- 4. NlpSimilarity properties ---- *)

  fun propSimilarityMetrics () =
    let
      val genShort = Gen.map String.concat
        (Gen.listOf (Gen.intRange (0, 10)) (Gen.elements wordPieces))
      val arbTriple : (string * string * string) Arb.arb = {
        gen = Gen.triple (genShort, genShort, genShort),
        co = Co.int o (fn (a, b, c) => String.size a + String.size b + String.size c),
        show = fn (a, b, c) =>
          "(" ^ String.toString a ^ ", " ^ String.toString b ^ ", " ^ String.toString c ^ ")",
        eq = NONE
      }
      fun inUnit r = r >= ~1e~12 andalso r <= 1.0 + 1e~12
      fun checkTriple (a, b, c) =
        let
          val levAB = Sim.levenshtein (a, b)
          val levBA = Sim.levenshtein (b, a)
          val levAC = Sim.levenshtein (a, c)
          val levBC = Sim.levenshtein (b, c)

          val dlAB = Sim.damerauLevenshtein (a, b)
          val dlBA = Sim.damerauLevenshtein (b, a)
          val dlAC = Sim.damerauLevenshtein (a, c)
          val dlBC = Sim.damerauLevenshtein (b, c)

          val osaAB = Sim.osa (a, b)
          val osaBA = Sim.osa (b, a)

          val jAB = Sim.jaro (a, b)
          val jBA = Sim.jaro (b, a)
          val jwAB = Sim.jaroWinkler (a, b)
          val jwBA = Sim.jaroWinkler (b, a)

          val jac1AB = Sim.ngramJaccard 1 (a, b)
          val jac1BA = Sim.ngramJaccard 1 (b, a)
          val jac2AB = Sim.ngramJaccard 2 (a, b)
          val jac2BA = Sim.ngramJaccard 2 (b, a)
          val cos2AB = Sim.ngramCosine 2 (a, b)
          val dice2AB = Sim.ngramDice 2 (a, b)
        in
          (* Identity and non-negativity *)
          Sim.levenshtein (a, a) = 0
          andalso Sim.damerauLevenshtein (a, a) = 0
          andalso Sim.osa (a, a) = 0
          andalso levAB >= 0 andalso dlAB >= 0
          (* Symmetry *)
          andalso levAB = levBA
          andalso dlAB = dlBA
          andalso osaAB = osaBA
          andalso approxEq 1e~12 (jAB, jBA)
          andalso approxEq 1e~12 (jwAB, jwBA)
          andalso approxEq 1e~12 (jac1AB, jac1BA)
          andalso approxEq 1e~12 (jac2AB, jac2BA)
          (* Triangle inequality for true metrics *)
          andalso levAC <= levAB + levBC
          andalso dlAC <= dlAB + dlBC
          (* Ordering between edit distances *)
          andalso dlAB <= osaAB andalso osaAB <= levAB
          (* Bounded [0, 1] similarity scores and self-similarity = 1.0 *)
          andalso inUnit jAB andalso inUnit jwAB
          andalso jwAB + 1e~12 >= jAB
          andalso approxEq 1e~12 (Sim.jaro (a, a), 1.0)
          andalso approxEq 1e~12 (Sim.jaroWinkler (a, a), 1.0)
          andalso inUnit jac1AB andalso inUnit jac2AB
          andalso inUnit cos2AB andalso inUnit dice2AB
          andalso approxEq 1e~12 (Sim.ngramJaccard 2 (a, a), 1.0)
          andalso approxEq 1e~12 (Sim.ngramCosine 2 (a, a), 1.0)
          andalso approxEq 1e~12 (Sim.ngramDice 2 (a, a), 1.0)
        end
    in
      check ("NlpSimilarity symmetry, triangle inequality & [0,1] bounds",
        Check.passed (Check.check cfg "similarity-metrics"
          (Prop.forAll arbTriple (Prop.holds o checkTriple))))
    end

  (* ---- 5. NlpCorpus, NlpTag, NlpParse properties ---- *)

  fun propConlluRoundtrip () =
    let
      val forms = Vector.fromList ["The", "cat", "ran", "\195\169l\195\168ve", "."]
      val uposes = Vector.fromList ["DET", "NOUN", "VERB", "NOUN", "PUNCT"]
      val deprels = Vector.fromList ["det", "nsubj", "root", "obj", "punct"]
      val genWordToken : int -> C.conllu_token Gen.gen = fn idx =>
        Gen.bind (Gen.elements forms) (fn form =>
        Gen.bind (Gen.elements uposes) (fn upos =>
        Gen.bind (Gen.elements deprels) (fn deprel =>
        Gen.bind (Gen.intRange (0, idx)) (fn head =>
        Gen.map (fn noSpace => {
          id = C.WordId idx,
          form = form,
          lemma = SOME form,
          upos = SOME upos,
          xpos = NONE,
          feats = [("Num", "Sing")],
          head = SOME head,
          deprel = SOME deprel,
          deps = [],
          misc = if noSpace then [("SpaceAfter", "No")] else []
        } : C.conllu_token) Gen.bool))))
      val genConlluSent : C.conllu_sentence Gen.gen =
        Gen.bind (Gen.intRange (1, 8)) (fn nToks =>
        Gen.bind (Gen.intRange (1, 999)) (fn sid =>
        let
          fun buildToks (i, acc) =
            if i > nToks then Gen.return (List.rev acc)
            else Gen.bind (genWordToken i) (fn t => buildToks (i + 1, t :: acc))
        in
          Gen.bind (buildToks (1, [])) (fn toks =>
          Gen.map (fn withMwt =>
            let
              val finalToks =
                if withMwt andalso nToks >= 2 then
                  let
                    val mwt : C.conllu_token = {
                      id = C.MultiwordId (1, 2),
                      form = "combo",
                      lemma = NONE,
                      upos = NONE,
                      xpos = NONE,
                      feats = [],
                      head = NONE,
                      deprel = NONE,
                      deps = [],
                      misc = []
                    }
                  in
                    Vector.fromList (mwt :: toks)
                  end
                else
                  Vector.fromList toks
              val sidStr = "s" ^ Int.toString sid
            in
              {
                comments = ["# sent_id = " ^ sidStr],
                sentId = SOME sidStr,
                text = NONE,
                tokens = finalToks
              } : C.conllu_sentence
            end) Gen.bool)
        end))
      val arbSents : C.conllu_sentence list Arb.arb = {
        gen = Gen.listOf (Gen.intRange (1, 4)) genConlluSent,
        co = Co.int o List.length,
        show = fn ss => Int.toString (List.length ss) ^ " conllu sents",
        eq = NONE
      }
      fun checkSents sents =
        let
          val txt1 = C.toConlluString sents
          val parsed = C.parseConlluString L.defaults txt1
          val txt2 = C.toConlluString parsed
        in
          parsed = sents andalso txt1 = txt2
        end
    in
      check ("NlpCorpus CoNLL-U parseConlluString <-> toConlluString round-trip",
        Check.passed (Check.check cfg "conllu-roundtrip"
          (Prop.forAll arbSents (Prop.holds o checkSents))))
    end

  fun propTagEntityRoundtrip () =
    let
      val schemeArb = Gen.elements (Vector.fromList [Tag.BIO, Tag.BILOU, Tag.IOBES])
      val labelGen = Gen.elements (Vector.fromList ["PER", "ORG", "LOC", "MISC"])
      val genSpansCase : (Tag.scheme * int * Tag.entity_span list) Gen.gen =
        Gen.bind schemeArb (fn sch =>
        Gen.bind (Gen.intRange (0, 20)) (fn nToks =>
        let
          fun loop (pos, acc) =
            if pos >= nToks then Gen.return (List.rev acc)
            else
              Gen.bind (Gen.intRange (0, 3)) (fn gap =>
                let val startT = pos + gap
                in
                  if startT >= nToks then Gen.return (List.rev acc)
                  else
                    Gen.bind (Gen.intRange (1, Int.min (4, nToks - startT))) (fn len =>
                    Gen.bind labelGen (fn lbl =>
                      loop (startT + len, {label = lbl, startToken = startT, endToken = startT + len} :: acc)))
                end)
        in
          Gen.map (fn sps => (sch, nToks, sps)) (loop (0, []))
        end))
      val arbCase = {
        gen = genSpansCase,
        co = Co.int o (fn (_, n, sps) => n + List.length sps),
        show = fn (_, n, sps) =>
          "n=" ^ Int.toString n ^ " spans=" ^ Int.toString (List.length sps),
        eq = NONE
      }
      fun checkCase (sch, nToks, spans) =
        let
          val tags = Tag.encodeEntities sch nToks spans
          val decoded = Tag.decodeEntities sch tags
        in
          Vector.length tags = nToks andalso decoded = spans
        end
    in
      check ("NlpTag BIO/BILOU/IOBES encodeEntities <-> decodeEntities round-trip",
        Check.passed (Check.check cfg "tag-entities-roundtrip"
          (Prop.forAll arbCase (Prop.holds o checkCase))))
    end

  fun propParseSexprAndCkyEarley () =
    let
      val posTags = Vector.fromList ["DT", "NN", "VB", "JJ"]
      val ntTags = Vector.fromList ["S", "NP", "VP", "PP"]
      val words = Vector.fromList ["the", "dog", "runs", "(paren)", "with space", "quote\"word"]
      fun genTree depth =
        if depth <= 0 then
          Gen.map2 P.Leaf (Gen.elements posTags, Gen.elements words)
        else
          Gen.frequency [
            (2, Gen.map2 P.Leaf (Gen.elements posTags, Gen.elements words)),
            (3, Gen.bind (Gen.elements ntTags) (fn lbl =>
                Gen.map (fn cs => P.Node (lbl, cs))
                  (Gen.listOf (Gen.intRange (1, 3)) (genTree (depth - 1)))))
          ]
      val arbTree : P.tree Arb.arb = {
        gen = genTree 3,
        co = Co.int o (fn _ => 0),
        show = P.treeToSexpr,
        eq = SOME (op =)
      }
      fun checkSexpr t =
        P.treeFromSexpr L.defaults (P.treeToSexpr t) = t

      (* Unambiguous weighted PCFG with unary, binary, and ternary rules *)
      val grammar = P.pcfgFromRules {
        start = "S",
        rules = [
          {lhs = "S", rhs = ["NP", "VP"], prob = 0.7},
          {lhs = "S", rhs = ["VP"], prob = 0.3},
          {lhs = "NP", rhs = ["DT", "NN"], prob = 0.6},
          {lhs = "NP", rhs = ["NN"], prob = 0.4},
          {lhs = "VP", rhs = ["VB"], prob = 0.5},
          {lhs = "VP", rhs = ["VB", "NP"], prob = 0.5}
        ]
      }
      val tokSeqGen : (string * string) vector Gen.gen =
        Gen.map Vector.fromList
          (Gen.listOf (Gen.intRange (1, 6))
            (Gen.pair (Gen.elements (Vector.fromList ["DT", "NN", "VB", "ADJ"]),
                       Gen.elements (Vector.fromList ["w"]))))
      val arbSent = {
        gen = tokSeqGen,
        co = Co.int o Vector.length,
        show = fn v => "len=" ^ Int.toString (Vector.length v),
        eq = NONE
      }
      fun checkCkyEarley sent =
        case (P.parseCky L.defaults grammar sent, P.parseEarley L.defaults grammar sent) of
          (NONE, NONE) => true
        | (SOME (t1, p1), SOME (t2, p2)) =>
            P.treeYield t1 = sent
            andalso P.treeYield t2 = sent
            andalso approxEq 1e~9 (p1, p2)
            andalso t1 = t2
        | _ => false
    in
      check ("NlpParse treeToSexpr <-> treeFromSexpr round-trip",
        Check.passed (Check.check cfg "parse-sexpr-roundtrip"
          (Prop.forAll arbTree (Prop.holds o checkSexpr))));
      check ("NlpParse CKY and Earley agree on PCFG parses and probabilities",
        Check.passed (Check.check cfg "parse-cky-earley"
          (Prop.forAll arbSent (Prop.holds o checkCkyEarley))))
    end

  (* ---- 6. NlpEval invariants ---- *)

  fun propEvalPerfectAndMonotonicity () =
    let
      val evalTokens = Vector.fromList ["the", "quick", "brown", "fox", "jumps", "over", "dog"]
      val genTokList =
        Gen.listOf (Gen.intRange (2, 10)) (Gen.elements evalTokens)
      val arbTokList = {
        gen = genTokList,
        co = Co.int o List.length,
        show = String.concatWith " ",
        eq = NONE
      }
      fun checkEval toks =
        let
          val text = String.concatWith " " toks
          val bExact = #score (E.sentenceBleu E.defaultBleuOptions {hyp = toks, refs = [toks]})
          val cExact = E.chrf E.defaultChrfOptions [(text, [text])]
          val r1Exact = #f1 (E.rouge E.Rouge1 {hyp = toks, refs = [toks]})
          val rLExact = #f1 (E.rouge E.RougeL {hyp = toks, refs = [toks]})
          val wExact = #rate (E.wer {ref = toks, hyp = toks})
          val cerExact = #rate (E.cer {ref = text, hyp = text})

          (* Perturbations: drop 1 token vs drop 2 tokens, or replace first token *)
          val hyp1 = "UNSEEN_TOK" :: List.tl toks
          val hypDrop1 = List.tl toks
          val hypDrop2 = List.tl hypDrop1
          val bPert = #score (E.sentenceBleu E.defaultBleuOptions {hyp = hyp1, refs = [toks]})
          val cPert = E.chrf E.defaultChrfOptions [(String.concatWith " " hyp1, [text])]
          val r1Pert = #f1 (E.rouge E.Rouge1 {hyp = hyp1, refs = [toks]})
          val rLPert = #f1 (E.rouge E.RougeL {hyp = hyp1, refs = [toks]})
          val wPert = #rate (E.wer {ref = toks, hyp = hyp1})
          val wDrop1 = #rate (E.wer {ref = toks, hyp = hypDrop1})
          val wDrop2 = #rate (E.wer {ref = toks, hyp = hypDrop2})
          val cerPert = #rate (E.cer {ref = text, hyp = "!" ^ String.extract (text, 1, NONE)})
        in
          approxEq 1e~9 (bExact, 1.0)
          andalso approxEq 1e~9 (cExact, 1.0)
          andalso approxEq 1e~9 (r1Exact, 1.0)
          andalso approxEq 1e~9 (rLExact, 1.0)
          andalso approxEq 1e~12 (wExact, 0.0)
          andalso approxEq 1e~12 (cerExact, 0.0)
          andalso bPert <= bExact + 1e~12
          andalso cPert < cExact + 1e~12
          andalso r1Pert < r1Exact + 1e~12
          andalso rLPert < rLExact + 1e~12
          andalso wPert > 0.0
          andalso cerPert > 0.0
          andalso wDrop1 <= wDrop2 + 1e~12
        end
    in
      check ("NlpEval BLEU/chrF/ROUGE/WER/CER perfect match & monotonicity",
        Check.passed (Check.check cfg "eval-perfect-monotonicity"
          (Prop.forAll arbTokList (Prop.holds o checkEval))))
    end

  val tests =
    Test.describe "nlp/props"
      [Test.it "offsetmap-roundtrip-monotonic" propOffsetMapRoundtripAndMonotonic,
       Test.it "datrie-roundtrip" propDaTrieRoundtrip,
       Test.it "aho-corasick-vs-naive" propAhoCorasickVsNaive,
       Test.it "suffix-array-lcp" propSuffixArrayInvariants,
       Test.it "bpe-and-tokenizer-roundtrip" propBpeAndTokenizerRoundtrip,
       Test.it "sentencepiece-roundtrip" propSentencePieceRoundtrip,
       Test.it "tiktoken-roundtrip" propTiktokenRoundtrip,
       Test.it "similarity-metrics" propSimilarityMetrics,
       Test.it "conllu-roundtrip" propConlluRoundtrip,
       Test.it "tag-entities-roundtrip" propTagEntityRoundtrip,
       Test.it "parse-sexpr-and-cky-earley" propParseSexprAndCkyEarley,
       Test.it "eval-perfect-monotonicity" propEvalPerfectAndMonotonicity]
end

structure NlpPropsMain = Main (struct val name = "nlp/props" val tests = NlpPropsTests.tests end)
val () = NlpPropsMain.main ()
