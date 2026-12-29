(* libraries: test/unit collections unicode pretty nlp nlp/morph *)
(* Unit tests for NlpPipeline and NlpRepl (M12b). *)
structure NlpPipelineReplTests =
struct
  val check = Expect.that
  val raises = Expect.raises

  structure E = NlpError
  structure L = NlpLimits
  structure S = NlpSpan
  structure D = NlpDoc
  structure P = NlpPipeline
  structure R = NlpRepl

  fun isErr cat (E.Error {category = c, ...}) = c = cat
    | isErr _ _ = false

  fun testPipelineBasicsAndStages () =
    let
      val p0 = P.empty
      val p1 = P.withStage ("tag-src", fn d => D.withProp ("src", "unit") d) p0
      val p2 = P.withSegmenter (SOME NlpSegment.defaultPunktEnglish) p1
      val p3 = P.withLangDetect LangDetect.defaultDetector p2
      val d = P.run p3 "Dr. Smith went to London. The quick brown fox jumps over the lazy dog."
      val batch = P.runBatch p2 ["Hello world.", "Goodbye!"]
    in
      check ("empty pipeline stageNames is []", P.stageNames p0 = []);
      check ("empty pipeline leaves text unchanged", D.text (P.run p0 "abc") = "abc");
      check ("stageNames preserves FIFO execution order",
        P.stageNames p3 = ["tag-src", "segment", "langDetect"]);
      check ("segmenter preserves props added by earlier stage",
        D.prop (d, "src") = SOME "unit");
      check ("segmenter detects 2 sentences and langDetect sets en",
        Vector.length (D.sentences d) = 2 andalso D.language d = SOME "en");
      check ("runBatch processes every document in order",
        List.length batch = 2
        andalso D.text (List.nth (batch, 0)) = "Hello world."
        andalso D.text (List.nth (batch, 1)) = "Goodbye!")
    end

  fun testPosAndLemmatizers () =
    let
      val corpus = [
        (Vector.fromList ["dogs", "run", "fast"], Vector.fromList ["NOUN", "VERB", "ADV"]),
        (Vector.fromList ["cats", "sleep", "quietly"], Vector.fromList ["NOUN", "VERB", "ADV"])
      ]
      val percPos = NlpTag.trainPerceptron {epochs = 5, seed = 0w11} corpus
      val hmmPos = NlpTag.trainHmm {smoothing = 1.0} corpus
      val crfPos = NlpTag.trainCrf {l2 = 0.1, maxIter = 20} corpus

      val englishLemma =
        fn uOpt => fn w =>
          Lemmatizer.lemmatizeEnglish
            (Option.getOpt (Option.map Lemmatizer.uposToPos uOpt, Lemmatizer.Other))
            w

      val pPerc =
        P.withLemmatizer englishLemma
          (P.withPosTagger (P.PosPerceptron percPos)
            (P.withSegmenter NONE P.empty))

      val pHmm =
        P.withStage ("lemmatizer:morphy",
          Lemmatizer.lemmatizeDoc (Lemmatizer.morphy {lookup = fn (pos, w) => pos = Lemmatizer.Noun andalso w = "dog"}))
          (P.withPosTagger (P.PosHmm hmmPos)
            (P.withSegmenter NONE P.empty))

      val pCrf =
        P.withPosTagger (P.PosCrf crfPos)
          (P.withSegmenter NONE P.empty)

      val hunDict =
        Hunspell.loadStrings {
          limits = L.strict,
          aff = "SET UTF-8\nSFX S Y 1\nSFX S 0 s .\n",
          dic = "2\ndog/S\ncat/S\n"
        }
      val pHun =
        P.withStage ("lemmatizer:hunspell",
          Lemmatizer.lemmatizeDoc (Lemmatizer.fromStemFn (Hunspell.stem hunDict)))
          (P.withSegmenter NONE P.empty)

      val pBadCustom =
        P.withPosTagger (P.PosCustom (fn _ => Vector.fromList []))
          (P.withSegmenter NONE P.empty)

      val dPerc = P.run pPerc "dogs run"
      val dHmm = P.run pHmm "dogs sleep"
      val dCrf = P.run pCrf "cats sleep"
      val dHun = P.run pHun "dogs cats"
    in
      check ("Perceptron POS + English lemmatizer tags and lemmatizes",
        #upos (Vector.sub (D.tokens dPerc, 0)) = SOME "NOUN"
        andalso #lemma (Vector.sub (D.tokens dPerc, 0)) = SOME "dog"
        andalso #upos (Vector.sub (D.tokens dPerc, 1)) = SOME "VERB");
      check ("HMM POS + Morphy lemmatizer resolves dogs -> dog",
        #upos (Vector.sub (D.tokens dHmm, 0)) = SOME "NOUN"
        andalso #lemma (Vector.sub (D.tokens dHmm, 0)) = SOME "dog");
      check ("CRF POS tags tokens",
        #upos (Vector.sub (D.tokens dCrf, 0)) = SOME "NOUN"
        andalso #upos (Vector.sub (D.tokens dCrf, 1)) = SOME "VERB");
      check ("Hunspell lemmatizer stems dogs -> dog and cats -> cat",
        #lemma (Vector.sub (D.tokens dHun, 0)) = SOME "dog"
        andalso #lemma (Vector.sub (D.tokens dHun, 1)) = SOME "cat");
      raises ("mismatched custom POS tagger length raises Format", isErr E.Format, fn () =>
        ignore (P.run pBadCustom "one two"))
    end

  fun testNerBackends () =
    let
      val nerCorpus = [
        (Vector.fromList ["Alice", "visited", "Paris"], Vector.fromList ["B-PER", "O", "B-LOC"]),
        (Vector.fromList ["Bob", "left", "Berlin"], Vector.fromList ["B-PER", "O", "B-LOC"])
      ]
      val nerPerc = NlpTag.trainPerceptron {epochs = 6, seed = 0w3} nerCorpus
      val nerHmm = NlpTag.trainHmm {smoothing = 1.0} nerCorpus
      val nerCrf = NlpTag.trainCrf {l2 = 0.1, maxIter = 20} nerCorpus
      val gaz = NlpTag.buildGazetteer {caseSensitive = false, tokenBoundary = true} [("New York", "LOC")]

      val dPerc = P.run (P.withNerTagger (P.NerPerceptron (NlpTag.BIO, nerPerc)) (P.withSegmenter NONE P.empty)) "Alice visited Paris"
      val dHmm = P.run (P.withNerTagger (P.NerHmm (NlpTag.BIO, nerHmm)) (P.withSegmenter NONE P.empty)) "Bob left Berlin"
      val dCrf = P.run (P.withNerTagger (P.NerCrf (NlpTag.BIO, nerCrf)) (P.withSegmenter NONE P.empty)) "Alice visited Paris"
      val dGaz = P.run (P.withNerTagger (P.NerGazetteer gaz) (P.withSegmenter NONE P.empty)) "Fly to new york soon."
      val dRe = P.run (P.withNerTagger (P.NerRegex [("\\d{4}", "YEAR")]) (P.withSegmenter NONE P.empty)) "Founded in 1999."
      val dReNoToks = P.run (P.withNerTagger (P.NerRegex [("\\d{4}", "YEAR")]) P.empty) "Born 2024"
      val dGazMulti = P.run (P.withNerTagger (P.NerGazetteer gaz) (P.withSegmenter NONE P.empty))
        "Start in New York. Visit New York again."
      val unsortedText = "New York"
      val unsortedToks = Vector.fromList [
        {id = 1, form = "York", span = S.byteSpan (4, 8), lemma = NONE, upos = NONE,
         xpos = NONE, feats = [], head = NONE, deprel = NONE, spaceAfter = false},
        {id = 2, form = "New", span = S.byteSpan (0, 3), lemma = NONE, upos = NONE,
         xpos = NONE, feats = [], head = NONE, deprel = NONE, spaceAfter = true}
      ]
      val dUnsorted = P.runDoc (P.withNerTagger (P.NerGazetteer gaz) P.empty)
        (D.withTokens unsortedToks (D.empty unsortedText))
    in
      check ("NerPerceptron extracts PER and LOC entities",
        Vector.length (D.entities dPerc) = 2
        andalso #label (Vector.sub (D.entities dPerc, 0)) = "PER"
        andalso #label (Vector.sub (D.entities dPerc, 1)) = "LOC");
      check ("NerHmm extracts PER and LOC entities",
        Vector.length (D.entities dHmm) = 2);
      check ("NerCrf extracts PER and LOC entities",
        Vector.length (D.entities dCrf) = 2);
      check ("NerGazetteer aligns multi-token entity [startToken, endToken)",
        Vector.length (D.entities dGaz) = 1
        andalso #startToken (Vector.sub (D.entities dGaz, 0)) = 2
        andalso #endToken (Vector.sub (D.entities dGaz, 0)) = 4
        andalso #label (Vector.sub (D.entities dGaz, 0)) = "LOC");
      check ("NerRegex matches YEAR with token alignment",
        Vector.length (D.entities dRe) = 1
        andalso #label (Vector.sub (D.entities dRe, 0)) = "YEAR"
        andalso S.slice (D.text dRe, #span (Vector.sub (D.entities dRe, 0))) = "1999");
      check ("NerRegex works even without prior segmentation",
        Vector.length (D.entities dReNoToks) = 1);
      check ("NerGazetteer binary-search alignment handles multiple matches and unsorted fallback",
        Vector.length (D.entities dGazMulti) = 2
        andalso #startToken (Vector.sub (D.entities dGazMulti, 0)) = 2
        andalso #endToken (Vector.sub (D.entities dGazMulti, 0)) = 4
        andalso #startToken (Vector.sub (D.entities dGazMulti, 1)) = 6
        andalso #endToken (Vector.sub (D.entities dGazMulti, 1)) = 8
        andalso Vector.length (D.entities dUnsorted) = 1
        andalso #startToken (Vector.sub (D.entities dUnsorted, 0)) = 0
        andalso #endToken (Vector.sub (D.entities dUnsorted, 0)) = 2);
      raises ("invalid NerRegex pattern raises Regex", isErr E.Regex, fn () =>
        ignore (P.withNerTagger (P.NerRegex [("[unclosed", "BAD")]) P.empty))
    end

  fun testEndToEndChaining () =
    let
      val posModel =
        NlpTag.trainPerceptron {epochs = 6, seed = 0w5} [
          (Vector.fromList ["The", "dogs", "chased", "cats", "."],
           Vector.fromList ["DET", "NOUN", "VERB", "NOUN", "PUNCT"])
        ]
      val gaz =
        NlpTag.buildGazetteer {caseSensitive = false, tokenBoundary = true}
          [("London", "LOC")]
      val depTrainDoc =
        let
          fun mkTok (id, form, upos, head, rel) : D.token = {
            id = id,
            form = form,
            span = S.byteSpan (0, 1),
            lemma = NONE,
            upos = SOME upos,
            xpos = NONE,
            feats = [],
            head = SOME head,
            deprel = SOME rel,
            spaceAfter = true
          }
          val text = "The dogs chased cats ."
          val toks = Vector.fromList [
            mkTok (1, "The", "DET", 2, "det"),
            mkTok (2, "dogs", "NOUN", 3, "nsubj"),
            mkTok (3, "chased", "VERB", 0, "root"),
            mkTok (4, "cats", "NOUN", 3, "obj"),
            mkTok (5, ".", "PUNCT", 3, "punct")
          ]
          val sents = Vector.fromList [{
            startToken = 0,
            endToken = 5,
            span = S.byteSpan (0, String.size text)
          }]
        in
          D.fromTokens {text = text, tokens = toks, sentences = sents}
        end
      val depModel =
        NlpParse.trainDepParser {system = NlpParse.ArcStandard, epochs = 6, seed = 0w9} [depTrainDoc]

      val pipe =
        P.withDepParser depModel
          (P.withNerTagger (P.NerGazetteer gaz)
            (P.withStage ("lemmatizer", Lemmatizer.lemmatizeDoc Lemmatizer.lemmatizeEnglish)
              (P.withPosTagger (P.PosPerceptron posModel)
                (P.withLangDetect LangDetect.defaultDetector
                  (P.withSegmenter (SOME NlpSegment.defaultPunktEnglish) P.empty)))))

      val input = "The dogs chased cats in London. They run fast."
      val doc = P.run pipe input
      val toks = D.tokens doc
      val ents = D.entities doc
    in
      check ("full pipeline stageNames lists all 6 stages",
        P.stageNames pipe = ["segment", "langDetect", "pos:perceptron", "lemmatizer", "ner:gazetteer", "depParser"]);
      check ("full pipeline detects language en and 2 sentences",
        D.language doc = SOME "en" andalso Vector.length (D.sentences doc) = 2);
      check ("full pipeline populates upos, lemma, head, and deprel",
        Vector.length toks = 11
        andalso #upos (Vector.sub (toks, 1)) = SOME "NOUN"
        andalso #lemma (Vector.sub (toks, 1)) = SOME "dog"
        andalso Option.isSome (#head (Vector.sub (toks, 2)))
        andalso Option.isSome (#deprel (Vector.sub (toks, 2))));
      check ("full pipeline detects London entity",
        Vector.length ents = 1 andalso #label (Vector.sub (ents, 0)) = "LOC")
    end

  fun testNlpReplPrinters () =
    let
      val savedMax = !R.maxTokens
      val savedAscii = !R.ascii
      val savedSpans = !R.showSpans
      fun restore () = (R.maxTokens := savedMax; R.ascii := savedAscii; R.showSpans := savedSpans)

      val docPipe =
        P.withStage ("meta", fn d => D.withProp ("source", "test") d)
          (P.withNerTagger (P.NerRegex [("\\d{4}", "YEAR")])
            (P.withStage ("lemmatizer", Lemmatizer.lemmatizeDoc Lemmatizer.lemmatizeEnglish)
              (P.withPosTagger (P.PosCustom (fn ts => Vector.tabulate (Vector.length ts, fn _ => "NOUN")))
                (P.withLangDetect LangDetect.defaultDetector
                  (P.withSegmenter NONE P.empty)))))
      val doc = P.run docPipe "Hello world 2026!"

      val tree =
        NlpParse.Node ("S", [
          NlpParse.Node ("NP", [NlpParse.Leaf ("DT", "The"), NlpParse.Leaf ("NN", "dog")]),
          NlpParse.Node ("VP", [NlpParse.Leaf ("VBZ", "runs")])
        ])

      val evalRep =
        NlpEval.classificationMetrics {
          gold = ["POS", "POS", "NEG", "NEG"],
          pred = ["POS", "NEG", "NEG", "NEG"]
        }
      val evalMany =
        NlpEval.classificationMetrics {
          gold = ["C1", "C2", "C3", "C4", "C5", "C6"],
          pred = ["C1", "C2", "C3", "C4", "C5", "C6"]
        }

      val () = (R.maxTokens := 2; R.ascii := true; R.showSpans := true)
      val docAscii = Pretty.render 100 (R.prettyDoc doc)
      val treeAscii = Pretty.render 100 (R.prettyParseTree tree)
      val evalAscii = Pretty.render 100 (R.prettyEval evalRep)
      val evalManyTrunc = Pretty.render 100 (R.prettyEval evalMany)

      val () = (R.maxTokens := 24; R.ascii := false; R.showSpans := false)
      val docUtf8 = Pretty.render 100 (R.prettyDoc doc)
      val treeUtf8 = Pretty.render 100 (R.prettyParseTree tree)
      val evalUtf8 = Pretty.render 100 (R.prettyEval evalRep)
      val savedOpts = R.getPrintOptions ()
      val () = R.setPrintOptions {maxTokens = 2, ascii = true, showSpans = true}
      val docViaSet = Pretty.render 100 (R.prettyDoc doc)
      val optsRoundtrip = R.getPrintOptions ()
      val () = R.setPrintOptions savedOpts
      val () = R.installPrinters ()
    in
      restore ();
      check ("setPrintOptions / getPrintOptions syncs with legacy refs",
        #maxTokens optsRoundtrip = 2 andalso #ascii optsRoundtrip andalso #showSpans optsRoundtrip
        andalso docViaSet = docAscii);
      check ("prettyDoc ascii truncates at maxTokens=2 and includes spans, entities, props",
        String.isSubstring "Doc:" docAscii
        andalso String.isSubstring "more tokens" docAscii
        andalso String.isSubstring "[0..5)" docAscii
        andalso String.isSubstring "Entities:" docAscii
        andalso String.isSubstring "Props: source=test" docAscii);
      check ("prettyDoc utf8 shows all tokens and omits spans when showSpans=false",
        String.isSubstring "\194\183" docUtf8
        andalso not (String.isSubstring "more tokens" docUtf8)
        andalso not (String.isSubstring "[0..5)" docUtf8));
      check ("prettyParseTree renders ASCII and UTF-8 trees",
        String.isSubstring "`- VP" treeAscii
        andalso String.isSubstring "\226\148\148\226\148\128 VP" treeUtf8
        andalso String.isSubstring "NN \"dog\"" treeUtf8);
      check ("prettyEval renders accuracy, F1, kappa, and confusion matrix",
        String.isSubstring "Eval: acc=0.7500" evalAscii
        andalso String.isSubstring "kappa=0.5000" evalAscii
        andalso String.isSubstring "Confusion (2x2):" evalUtf8
        andalso String.isSubstring "4 more classes" evalManyTrunc)
    end

  fun testSigExamples () =
    let
      val p1 = P.stageNames P.empty = []
      val p2 = P.stageNames (P.withStage ("upper", fn d => D.withProp ("k", "v") d) P.empty) = ["upper"]
      val p3 = Vector.length (D.tokens (P.run (P.withSegmenter NONE P.empty) "Hi there.")) = 3
      val p4 = D.language (P.run (P.withLangDetect LangDetect.defaultDetector P.empty) "The quick brown fox jumps over the lazy dog.") = SOME "en"
      val p5 =
        let
          val p = P.withLemmatizer (fn uOpt => fn w => if uOpt = SOME "VERB" andalso w = "running" then "run" else w) (P.withPosTagger (P.PosCustom (fn ts => Vector.tabulate (Vector.length ts, fn _ => "VERB"))) (P.withSegmenter NONE P.empty))
        in #lemma (Vector.sub (D.tokens (P.run p "running"), 0)) = SOME "run" end
      val p8 =
        let
          val m = NlpTag.trainPerceptron {epochs = 3, seed = 0w1} [(Vector.fromList ["dog"], Vector.fromList ["NOUN"])]
          val p = P.withPosTagger (P.PosPerceptron m) (P.withSegmenter NONE P.empty)
        in #upos (Vector.sub (D.tokens (P.run p "dog"), 0)) = SOME "NOUN" end
      val p9 =
        let
          val g = NlpTag.buildGazetteer {caseSensitive = false, tokenBoundary = true} [("Paris", "LOC")]
          val p = P.withNerTagger (P.NerGazetteer g) (P.withSegmenter NONE P.empty)
        in Vector.length (D.entities (P.run p "Visit paris.")) = 1 end
      val p10 =
        let
          val tok = {id = 1, form = "go", span = {startByte = 0, endByte = 2}, lemma = NONE, upos = SOME "VERB", xpos = NONE, feats = [], head = SOME 0, deprel = SOME "root", spaceAfter = false}
          val d = D.fromTokens {text = "go", tokens = Vector.fromList [tok], sentences = Vector.fromList [{startToken = 0, endToken = 1, span = {startByte = 0, endByte = 2}}]}
          val m = NlpParse.trainDepParser {system = NlpParse.ArcStandard, epochs = 3, seed = 0w1} [d]
          val p = P.withDepParser m P.empty
        in #head (Vector.sub (D.tokens (P.runDoc p d), 0)) = SOME 0 end
      val p11 = P.stageNames (P.withLangDetect LangDetect.defaultDetector (P.withSegmenter NONE P.empty)) = ["segment", "langDetect"]
      val p12 = D.text (P.runDoc P.empty (D.empty "hi")) = "hi"
      val p13 = D.text (P.run P.empty "Rune") = "Rune"
      val p14 = List.length (P.runBatch (P.withSegmenter NONE P.empty) ["One.", "Two."]) = 2

      val r1 = String.isSubstring "Doc:" (Pretty.render 80 (R.prettyDoc (NlpSegment.segmentDoc NONE "Hello.")))
      val r3 = String.isSubstring "NP" (Pretty.render 80 (R.prettyParseTree (NlpParse.Node ("NP", [NlpParse.Leaf ("NN", "dog")]))))
      val r4 = String.isSubstring "Eval:" (Pretty.render 80 (R.prettyEval (NlpEval.classificationMetrics {gold = ["A", "B"], pred = ["A", "B"]})))
      val r5 = (R.installPrinters (); true)
    in
      check ("all signature Example claims pass",
        p1 andalso p2 andalso p3 andalso p4 andalso p5
        andalso p8 andalso p9 andalso p10 andalso p11 andalso p12 andalso p13 andalso p14
        andalso r1 andalso r3 andalso r4 andalso r5)
    end

  val tests =
    Test.describe "nlp/pipeline-repl"
      [Test.it "pipeline-basics-and-stages" testPipelineBasicsAndStages,
       Test.it "pipeline-pos-and-lemmatizers" testPosAndLemmatizers,
       Test.it "pipeline-ner-backends" testNerBackends,
       Test.it "pipeline-end-to-end" testEndToEndChaining,
       Test.it "nlp-repl-printers" testNlpReplPrinters,
       Test.it "signature-examples" testSigExamples]
end

structure NlpPipelineReplMain =
  Main (struct val name = "nlp/pipeline-repl" val tests = NlpPipelineReplTests.tests end)
val () = NlpPipelineReplMain.main ()
