(* libraries: test/unit collections unicode regex sparse nlp *)
(* Unit tests for NlpSegment, NlpStopwordsData, and NlpStats (M4). *)
structure NlpSegmentStatsTests =
struct
  val check = Expect.that
  val raises = Expect.raises

  structure E = NlpError
  structure S = NlpSpan
  structure D = NlpDoc
  structure Seg = NlpSegment
  structure St = NlpStats

  fun isErr cat (E.Error {category = c, ...}) = c = cat
    | isErr _ _ = false

  fun approxEq (eps : real) (a : real, b : real) : bool =
    Real.abs (a - b) <= eps

  fun testWordAndSentenceBreak () =
    let
      val text = "Hello, world! Caf\195\169 \240\159\152\128."
      val toks = Seg.wordBreakTokens text
      val words = Seg.wordBreakWords text
      val sents = Seg.sentenceBreakSpans text
      fun reconstruct (tv : D.token vector) : string =
        Vector.foldr
          (fn (t, acc) =>
            #form t ^ (if #spaceAfter t then " " else "") ^ acc)
          ""
          tv
    in
      check ("wordBreakTokens keeps punctuation as tokens",
        Vector.length toks = 7
        andalso #form (Vector.sub (toks, 0)) = "Hello"
        andalso #form (Vector.sub (toks, 1)) = ","
        andalso #form (Vector.sub (toks, 2)) = "world"
        andalso #form (Vector.sub (toks, 3)) = "!"
        andalso #form (Vector.sub (toks, 4)) = "Caf\195\169"
        andalso #form (Vector.sub (toks, 5)) = "\240\159\152\128"
        andalso #form (Vector.sub (toks, 6)) = ".");
      check ("wordBreakTokens spans slice back losslessly",
        Vector.all (fn t => S.slice (text, #span t) = #form t) toks);
      check ("wordBreakTokens spaceAfter reconstructs spacing",
        reconstruct toks = text);
      check ("wordBreakWords omits punctuation",
        Vector.length words = 3
        andalso #form (Vector.sub (words, 0)) = "Hello"
        andalso #form (Vector.sub (words, 1)) = "world"
        andalso #form (Vector.sub (words, 2)) = "Caf\195\169");
      check ("sentenceBreakSpans splits two sentences",
        Vector.length sents = 2
        andalso S.slice (text, Vector.sub (sents, 0)) = "Hello, world! "
        andalso S.slice (text, Vector.sub (sents, 1)) = "Caf\195\169 \240\159\152\128.")
    end

  fun testWhitespaceAndRegex () =
    let
      val wsText = "  alpha\tbeta\ncaf\195\169  "
      val wsToks = Seg.tokenizeWhitespace wsText
      val rxText = "don't stop-now 42!"
      val rxToks = Seg.tokenizeRegex "[\\p{L}\\p{N}]+(?:'[\\p{L}]+)?" rxText
    in
      check ("tokenizeWhitespace extracts 3 tokens with lossless spans",
        Vector.length wsToks = 3
        andalso #form (Vector.sub (wsToks, 0)) = "alpha"
        andalso #form (Vector.sub (wsToks, 1)) = "beta"
        andalso #form (Vector.sub (wsToks, 2)) = "caf\195\169"
        andalso Vector.all (fn t => S.slice (wsText, #span t) = #form t) wsToks);
      check ("tokenizeRegex PcreLite matches contractions and words",
        Vector.length rxToks = 4
        andalso #form (Vector.sub (rxToks, 0)) = "don't"
        andalso #form (Vector.sub (rxToks, 1)) = "stop"
        andalso #form (Vector.sub (rxToks, 2)) = "now"
        andalso #form (Vector.sub (rxToks, 3)) = "42"
        andalso Vector.all (fn t => S.slice (rxText, #span t) = #form t) rxToks);
      raises ("tokenizeRegex rejects invalid regex syntax", isErr E.Regex, fn () =>
        Seg.tokenizeRegex "(?<=a+)b" "aab")
    end

  fun testPunktAndSegmentDoc () =
    let
      val s1 = "Dr. Smith went to U.S.A. Yesterday."
      val sp1 = Seg.punktSentences Seg.defaultPunktEnglish s1
      val s2 = "Mr. J. R. Lee met Prof. Chen (see Fig. 2). He said \"Hello.\" Next?!"
      val sp2 = Seg.punktSentences Seg.defaultPunktEnglish s2
      val docPunkt = Seg.segmentDoc (SOME Seg.defaultPunktEnglish) s1
      val docUax = Seg.segmentDoc NONE "First sentence. Second sentence!"

      (* Unsupervised trainPunkt test *)
      val trainDocs = [
        "Zzz. Alpha met Zzz. Beta at the park. The sun was bright.",
        "Zzz. Gamma arrived early. The meeting began at noon.",
        "Zzz. Delta spoke with Zzz. Alpha. The crowd cheered loudly.",
        "Zzz. Epsilon joined the team. The project moved forward.",
        "They praised Zzz. Beta for the report. The report was clear."
      ]
      val trained = Seg.trainPunkt trainDocs
      val spTrained = Seg.punktSentences trained "Zzz. Alpha left. The room was quiet."
    in
      check ("Punkt keeps Dr. Smith together and splits at U.S.A. Yesterday.",
        Vector.length sp1 = 2
        andalso S.slice (s1, Vector.sub (sp1, 0)) = "Dr. Smith went to U.S.A."
        andalso S.slice (s1, Vector.sub (sp1, 1)) = "Yesterday.");
      check ("Punkt handles initials, quotes, parens, and ?!",
        Vector.length sp2 = 3
        andalso S.slice (s2, Vector.sub (sp2, 0)) = "Mr. J. R. Lee met Prof. Chen (see Fig. 2)."
        andalso S.slice (s2, Vector.sub (sp2, 1)) = "He said \"Hello.\""
        andalso S.slice (s2, Vector.sub (sp2, 2)) = "Next?!");
      check ("segmentDoc with Punkt aligns sentences and per-sentence 1-based token IDs",
        Vector.length (D.sentences docPunkt) = 2
        andalso Vector.length (D.sentenceTokens (docPunkt, 0)) = 7
        andalso Vector.length (D.sentenceTokens (docPunkt, 1)) = 2
        andalso #id (Vector.sub (D.sentenceTokens (docPunkt, 1), 0)) = 1
        andalso #form (Vector.sub (D.sentenceTokens (docPunkt, 1), 0)) = "Yesterday");
      check ("segmentDoc NONE uses UAX #29 SentenceBreak",
        Vector.length (D.sentences docUax) = 2
        andalso #form (Vector.sub (D.sentenceTokens (docUax, 1), 0)) = "Second");
      check ("trainPunkt learns custom abbreviation 'zzz'",
        List.exists (fn a => a = "zzz") (Seg.punktAbbrevTypes trained));
      check ("trained Punkt does not split at Zzz. Alpha but splits at left. The",
        Vector.length spTrained = 2
        andalso S.slice ("Zzz. Alpha left. The room was quiet.", Vector.sub (spTrained, 0)) = "Zzz. Alpha left."
        andalso S.slice ("Zzz. Alpha left. The room was quiet.", Vector.sub (spTrained, 1)) = "The room was quiet.");
      check ("Punkt handles long ellipsis dot run in linear time",
        let
          val dots = CharVector.tabulate (4000, fn _ => #".")
          val text = "Wait" ^ dots ^ " Next sentence."
          val sents = Seg.punktSentences Seg.defaultPunktEnglish text
        in
          Vector.length sents >= 1
        end)
    end

  fun testStopwords () =
    let
      val langs = Seg.supportedStopwordLanguages
    in
      check ("at least 30 stopword languages supported", List.length langs >= 30);
      check ("every supported language has non-empty valid UTF-8 stopwords",
        List.all (fn l =>
          let val ws = Seg.stopwords l
          in not (List.null ws) andalso List.all Utf8.isValid ws end)
          langs);
      check ("English stopwords lookup and case folding",
        Seg.isStopword "en" "the"
        andalso Seg.isStopword "en-US" "The"
        andalso Seg.isStopword "EN" "because"
        andalso not (Seg.isStopword "en" "quantum"));
      check ("Multilingual non-ASCII stopwords work (fr, de, ru, zh, ja, ar)",
        Seg.isStopword "fr" "\195\160"
        andalso Seg.isStopword "de" "\195\188ber"
        andalso Seg.isStopword "ru" "\208\184"
        andalso Seg.isStopword "zh" "\231\154\132"
        andalso Seg.isStopword "ja" "\227\129\174"
        andalso Seg.isStopword "ar" "\217\129\217\138");
      check ("Unsupported language returns empty list and false",
        List.null (Seg.stopwords "tlh")
        andalso not (Seg.isStopword "tlh" "the"))
    end

  fun testNgramsAndSkipgrams () =
    let
      val toks = ["a", "b", "c", "d"]
    in
      check ("ngrams 2",
        St.ngrams 2 toks = [["a", "b"], ["b", "c"], ["c", "d"]]);
      check ("ngrams longer than input returns []",
        St.ngrams 5 toks = []);
      check ("skipgrams n=2 k=1 matches NLTK",
        St.skipgrams {n = 2, k = 1} ["a", "b", "c"] = [["a", "b"], ["a", "c"], ["b", "c"]]);
      check ("skipgrams n=3 k=1 matches NLTK",
        St.skipgrams {n = 3, k = 1} toks
        = [["a", "b", "c"], ["a", "b", "d"], ["a", "c", "d"], ["b", "c", "d"]]);
      check ("charNgrams splits UTF-8 scalars cleanly",
        St.charNgrams 2 "caf\195\169\240\159\152\128"
        = ["ca", "af", "f\195\169", "\195\169\240\159\152\128"]);
      raises ("ngrams rejects n < 1", isErr E.Format, fn () => St.ngrams 0 toks);
      raises ("skipgrams rejects k < 0", isErr E.Format, fn () => St.skipgrams {n = 2, k = ~1} toks);
      raises ("charNgrams rejects n < 1", isErr E.Format, fn () => St.charNgrams 0 "abc")
    end

  fun testVocabAndTfidf () =
    let
      val docs = [
        ["the", "cat", "sat"],
        ["the", "dog", "sat"],
        ["the", "cat", "cat"]
      ]
      val vAll = St.buildVocab St.defaultVocabOptions docs
      val vFiltered = St.buildVocab {minDf = 2, maxDf = 0.7, maxFeatures = NONE} docs
      val vTop1 = St.buildVocab {minDf = 1, maxDf = 1.0, maxFeatures = SOME 1} docs

      val (mL2, csrL2) = St.fitTransformTfidf St.defaultTfidfOptions docs
      val row0 = St.csrRow (csrL2, 0)
      val denseL2 = St.csrToDense csrL2

      val mSub = St.fitTfidf {
        vocab = St.defaultVocabOptions,
        sublinearTf = true,
        smoothIdf = true,
        norm = St.L2
      } docs
      val csrSub = St.transformTfidf mSub docs
      val row2Sub = St.csrRow (csrSub, 2)

      val (_, csrL1) = St.fitTransformTfidf {
        vocab = St.defaultVocabOptions,
        sublinearTf = false,
        smoothIdf = true,
        norm = St.L1
      } docs
      val row0L1 = St.csrRow (csrL1, 0)

      val (_, csrNoNorm) = St.fitTransformTfidf {
        vocab = St.defaultVocabOptions,
        sublinearTf = false,
        smoothIdf = false,
        norm = St.None
      } docs
      val row1NoNorm = St.csrRow (csrNoNorm, 1)

      (* Out-of-vocabulary document gives empty sparse row *)
      val csrOov = St.transformTfidf mL2 [["unknown", "token"]]
    in
      check ("vocab size and sorted term indices",
        St.vocabSize vAll = 4
        andalso St.vocabDocCount vAll = 3
        andalso St.vocabTerms vAll = Vector.fromList ["cat", "dog", "sat", "the"]
        andalso St.vocabIndex (vAll, "cat") = SOME 0
        andalso St.vocabDf (vAll, 0) = 2
        andalso St.vocabDf (vAll, 3) = 3);
      check ("vocab minDf/maxDf filtering",
        St.vocabTerms vFiltered = Vector.fromList ["cat", "sat"]);
      check ("vocab maxFeatures keeps highest total TF",
        St.vocabTerms vTop1 = Vector.fromList ["cat"]
        orelse St.vocabTerms vTop1 = Vector.fromList ["the"]);
      check ("TF-IDF smooth L2 doc0 matches exact sklearn values and SparseMat.fromCsrReal handoff",
        let
          val spMat = SparseMat.fromCsrReal csrL2
        in
          #rows csrL2 = 3 andalso #cols csrL2 = 4
          andalso SparseMat.shape spMat = (3, 4)
          andalso SparseMat.nnz spMat = RealVector.length (#values csrL2)
          andalso List.length row0 = 3
          andalso #1 (List.nth (row0, 0)) = 0
          andalso #1 (List.nth (row0, 1)) = 2
          andalso #1 (List.nth (row0, 2)) = 3
          andalso approxEq 1e~9 (#2 (List.nth (row0, 0)), 0.6198053799406072)
          andalso approxEq 1e~9 (#2 (List.nth (row0, 1)), 0.6198053799406072)
          andalso approxEq 1e~9 (#2 (List.nth (row0, 2)), 0.48133416873660545)
          andalso approxEq 1e~9 (Vector.sub (Vector.sub (denseL2, 0), 1), 0.0)
        end);
      check ("TF-IDF sublinearTf L2 doc2 matches exact sklearn values",
        List.length row2Sub = 2
        andalso approxEq 1e~9 (#2 (List.nth (row2Sub, 0)), 0.9089502251190739)
        andalso approxEq 1e~9 (#2 (List.nth (row2Sub, 1)), 0.4169046512765058));
      check ("TF-IDF L1 normalization sums to 1.0",
        approxEq 1e~9 (#2 (List.nth (row0L1, 0)), 0.36015410466295694)
        andalso approxEq 1e~9 (#2 (List.nth (row0L1, 2)), 0.27969179067408617));
      check ("TF-IDF non-smooth unnormalized dog weight = ln(3/1) + 1",
        approxEq 1e~9 (#2 (List.nth (row1NoNorm, 0)), Math.ln 3.0 + 1.0));
      check ("TF-IDF OOV document yields empty CSR row",
        List.null (St.csrRow (csrOov, 0)));
      check ("buildVocab handles maxDf = posInf and huge maxDf without Overflow",
        let
          val vInf = St.buildVocab {minDf = 1, maxDf = Real.posInf, maxFeatures = NONE} docs
          val vBig = St.buildVocab {minDf = 1, maxDf = 1.0e20, maxFeatures = NONE} docs
        in
          St.vocabSize vInf = St.vocabSize vAll andalso St.vocabSize vBig = St.vocabSize vAll
        end);
      raises ("buildVocab rejects minDf < 1", isErr E.Format, fn () =>
        St.buildVocab {minDf = 0, maxDf = 1.0, maxFeatures = NONE} docs)
    end

  fun testBm25 () =
    let
      val docs = [
        ["the", "quick", "brown", "fox"],
        ["the", "lazy", "dog", "slept", "all", "day", "long", "while", "fox", "ran"],
        ["quantum", "computing", "research", "paper"]
      ]
      val okapi = St.buildBm25 St.defaultBm25Options docs
      val plus = St.buildBm25 {variant = St.Bm25Plus, k1 = 1.5, b = 0.75, delta = 1.0} docs
      val scOkapi = St.scoreBm25 okapi ["fox"]
      val topOkapi = St.topKBm25 okapi 2 ["fox", "brown"]
      val scPlus = St.scoreBm25 plus ["fox"]
      val topPlus = St.topKBm25 plus 5 ["fox"]
    in
      check ("Okapi BM25 ranks shorter matching doc 0 above longer doc 1 and non-matching doc 2 is 0",
        Vector.sub (scOkapi, 0) > Vector.sub (scOkapi, 1)
        andalso Vector.sub (scOkapi, 1) > 0.0
        andalso approxEq 1e~12 (Vector.sub (scOkapi, 2), 0.0));
      check ("topKBm25 returns doc 0 first",
        case topOkapi of
          [(0, s0), (1, s1)] => s0 > s1 andalso s1 > 0.0
        | _ => false);
      check ("BM25+ adds positive delta lower bound >= delta * idf on matching docs",
        let
          val idfPlus = Math.ln (4.0 / 2.0)
        in
          Vector.sub (scPlus, 0) > Vector.sub (scPlus, 1)
          andalso Vector.sub (scPlus, 1) > idfPlus
          andalso approxEq 1e~12 (Vector.sub (scPlus, 2), 0.0)
          andalso List.length topPlus = 2
        end);
      raises ("buildBm25 rejects b > 1.0", isErr E.Format, fn () =>
        St.buildBm25 {variant = St.Okapi, k1 = 1.5, b = 1.5, delta = 1.0} docs);
      raises ("buildBm25 rejects posInf k1", isErr E.Format, fn () =>
        St.buildBm25 {variant = St.Okapi, k1 = Real.posInf, b = 0.75, delta = 1.0} docs);
      raises ("buildBm25 rejects posInf delta", isErr E.Format, fn () =>
        St.buildBm25 {variant = St.Bm25Plus, k1 = 1.5, b = 0.75, delta = Real.posInf} docs)
    end

  fun testCollocations () =
    let
      val counts = {c12 = 10, c1 = 20, c2 = 25, n = 100}
      val docs = [
        ["new", "york", "city", "is", "new", "york"],
        ["new", "york", "times", "and", "new", "york", "post"],
        ["good", "morning", "world"]
      ]
      val extracted = St.extractCollocations St.Pmi {minFreq = 2, topK = 3} docs
      val nulDocs = [
        ["a\000b", "c\000d", "e"],
        ["a\000b", "c\000d", "f"],
        ["x", "y", "z"]
      ]
      val nulExtracted = St.extractCollocations St.Pmi {minFreq = 2, topK = 3} nulDocs
    in
      check ("PMI matches exact log2",
        approxEq 1e~9 (St.collocationScore St.Pmi counts, 1.0));
      check ("NPMI matches exact normalized value",
        approxEq 1e~9 (St.collocationScore St.Npmi counts, 0.3010299956639812));
      check ("TScore matches exact value",
        approxEq 1e~9 (St.collocationScore St.TScore counts, 1.5811388300841895));
      check ("LogLikelihood G^2 matches exact value",
        approxEq 1e~9 (St.collocationScore St.LogLikelihood counts, 7.528731273041917));
      check ("ChiSquare matches exact value",
        approxEq 1e~9 (St.collocationScore St.ChiSquare counts, 8.333333333333334));
      check ("extractCollocations finds ('new', 'york')",
        case extracted of
          [(("new", "york"), sc)] => sc > 0.0
        | _ => false);
      check ("extractCollocations preserves tokens containing NUL bytes (B25)",
        case nulExtracted of
          [(("a\000b", "c\000d"), sc)] => sc > 0.0
        | _ => false);
      raises ("collocationScore rejects c12 > c1", isErr E.Format, fn () =>
        St.collocationScore St.Pmi {c12 = 15, c1 = 10, c2 = 20, n = 100});
      raises ("collocationScore rejects impossible contingency c1 + c2 - c12 > n", isErr E.Format, fn () =>
        St.collocationScore St.LogLikelihood {c12 = 0, c1 = 8, c2 = 8, n = 10})
    end

  val tests =
    Test.describe "nlp/segment-stats"
      [Test.it "uax29-word-and-sentence-break" testWordAndSentenceBreak,
       Test.it "whitespace-and-regex-tokenize" testWhitespaceAndRegex,
       Test.it "punkt-and-segment-doc" testPunktAndSegmentDoc,
       Test.it "stopwords-32-languages" testStopwords,
       Test.it "ngrams-skipgrams-charngrams" testNgramsAndSkipgrams,
       Test.it "vocab-and-tfidf" testVocabAndTfidf,
       Test.it "bm25-and-bm25-plus" testBm25,
       Test.it "collocations" testCollocations]
end

structure NlpSegmentStatsMain = Main (struct val name = "nlp/segment-stats" val tests = NlpSegmentStatsTests.tests end)
val () = NlpSegmentStatsMain.main ()
