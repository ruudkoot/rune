(* Standalone Rune-only example: spaCy-style Pipeline, CoNLL-U v2 Streaming,
   Perceptron/CRF POS+NER, Arc-Eager Dependency Parsing, NlpEval & NlpRel. *)
structure SpacyPipelineConlluExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("spacy_pipeline_conllu failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  infix 1 |>
  fun (x : 'a) |> (f : 'a -> 'b) : 'b = f x

  fun runPipelineAndParsing () : NlpDoc.t * NlpDoc.t =
    let
      (* 1. Train Averaged Perceptron POS tagger *)
      val posTrain = [
        (Vector.fromList ["Ada", "wrote", "code", "in", "London", "."],
         Vector.fromList ["PROPN", "VERB", "NOUN", "ADP", "PROPN", "PUNCT"]),
        (Vector.fromList ["Alan", "built", "engines", "in", "Cambridge", "."],
         Vector.fromList ["PROPN", "VERB", "NOUN", "ADP", "PROPN", "PUNCT"]),
        (Vector.fromList ["Grace", "ran", "tests", "in", "Boston", "."],
         Vector.fromList ["PROPN", "VERB", "NOUN", "ADP", "PROPN", "PUNCT"])
      ]
      val posModel = NlpTag.trainPerceptron {epochs = 8, seed = 0w11} posTrain

      (* 2. Train First-Order Linear-Chain CRF NER tagger (BIO scheme) *)
      val nerTrain = [
        (Vector.fromList ["Ada", "wrote", "code", "in", "London", "."],
         Vector.fromList ["B-PER", "O", "O", "O", "B-LOC", "O"]),
        (Vector.fromList ["Alan", "built", "engines", "in", "Cambridge", "."],
         Vector.fromList ["B-PER", "O", "O", "O", "B-LOC", "O"]),
        (Vector.fromList ["Grace", "ran", "tests", "in", "Boston", "."],
         Vector.fromList ["B-PER", "O", "O", "O", "B-LOC", "O"])
      ]
      val nerModel = NlpTag.trainCrf {l2 = 0.1, maxIter = 25} nerTrain

      (* 3. Train Arc-Eager transition dependency parser on annotated NlpDoc.t *)
      val goldConllu =
        "# sent_id = train1\n" ^
        "# text = Ada wrote code in London.\n" ^
        "1\tAda\tAda\tPROPN\tNNP\t_\t2\tnsubj\t_\t_\n" ^
        "2\twrote\twrite\tVERB\tVBD\t_\t0\troot\t_\t_\n" ^
        "3\tcode\tcode\tNOUN\tNN\t_\t2\tobj\t_\t_\n" ^
        "4\tin\tin\tADP\tIN\t_\t5\tcase\t_\t_\n" ^
        "5\tLondon\tLondon\tPROPN\tNNP\t_\t2\tobl\t_\tSpaceAfter=No\n" ^
        "6\t.\t.\tPUNCT\t.\t_\t2\tpunct\t_\t_\n\n" ^
        "# sent_id = train2\n" ^
        "# text = Alan built engines in Cambridge.\n" ^
        "1\tAlan\tAlan\tPROPN\tNNP\t_\t2\tnsubj\t_\t_\n" ^
        "2\tbuilt\tbuild\tVERB\tVBD\t_\t0\troot\t_\t_\n" ^
        "3\tengines\tengine\tNOUN\tNNS\t_\t2\tobj\t_\t_\n" ^
        "4\tin\tin\tADP\tIN\t_\t5\tcase\t_\t_\n" ^
        "5\tCambridge\tCambridge\tPROPN\tNNP\t_\t2\tobl\t_\tSpaceAfter=No\n" ^
        "6\t.\t.\tPUNCT\t.\t_\t2\tpunct\t_\t_\n\n"
      val goldSents = NlpCorpus.parseConlluString NlpLimits.defaults goldConllu
      val goldDocs = List.map NlpCorpus.conlluToDoc goldSents
      val depModel = NlpParse.trainDepParser
        {system = NlpParse.ArcEager, epochs = 8, seed = 0w23} goldDocs

      (* 4. Compose spaCy-style NlpPipeline *)
      val det = LangDetect.withAllowList ["en", "fr", "de", "es"] LangDetect.defaultDetector
      val pipe =
        NlpPipeline.empty
        |> (fn p => NlpPipeline.withSegmenter (SOME NlpSegment.defaultPunktEnglish) p)
        |> (fn p => NlpPipeline.withLangDetect det p)
        |> (fn p => NlpPipeline.withPosTagger (NlpPipeline.PosPerceptron posModel) p)
        |> (fn p => NlpPipeline.withStage ("lemmatizer", Lemmatizer.lemmatizeDoc Lemmatizer.lemmatizeEnglish) p)
        |> (fn p => NlpPipeline.withNerTagger (NlpPipeline.NerCrf (NlpTag.BIO, nerModel)) p)
        |> (fn p => NlpPipeline.withDepParser depModel p)

      val doc = NlpPipeline.run pipe "Ada wrote code in London."
      val goldDoc = List.hd goldDocs
      val toks = NlpDoc.tokens doc
      val ents = NlpDoc.entities doc
      val () = need (NlpDoc.language doc = SOME "en", "Expected language 'en'")
      val () = need (Vector.length toks = 6, "Expected 6 tokens")
      val () = need (Vector.length ents >= 2, "Expected >= 2 NER entities")
      val () = need (#lemma (Vector.sub (toks, 1)) = SOME "write",
                     "Expected lemma 'write' for 'wrote'")
      val () = need (Option.isSome (#head (Vector.sub (toks, 0))),
                     "Expected dependency head on token 0")
    in
      print ("  Pipeline: stages=" ^ Int.toString (List.length (NlpPipeline.stageNames pipe))
             ^ ", tokens=" ^ Int.toString (Vector.length toks)
             ^ ", entities=" ^ Int.toString (Vector.length ents) ^ "\n");
      (goldDoc, doc)
    end

  fun runConlluStreamingEvalAndRel (goldDoc : NlpDoc.t, predDoc : NlpDoc.t) : unit =
    let
      (* 1. O(1) line-pull streaming CoNLL-U v2 with MWT (1-2) and empty node (2.1) *)
      val conlluPayload =
        "# sent_id = s1\n" ^
        "# text = Al park\n" ^
        "1-2\tAl\t_\t_\t_\t_\t_\t_\t_\t_\n" ^
        "1\ta\ta\tADP\tE\t_\t3\tcase\t3:case\t_\n" ^
        "2\til\til\tDET\tRD\tDefinite=Def\t3\tdet\t3:det\t_\n" ^
        "2.1\tgo\tgo\tVERB\tV\t_\t_\t_\t0:root\tCopyOf=1\n" ^
        "3\tpark\tpark\tNOUN\tS\tNumber=Sing\t0\troot\t0:root\tSpaceAfter=No\n\n" ^
        "# sent_id = s2\n" ^
        "# text = Dogs bark.\n" ^
        "1\tDogs\tdog\tNOUN\tNNS\tNumber=Plur\t2\tnsubj\t_\t_\n" ^
        "2\tbark\tbark\tVERB\tVBP\t_\t0\troot\t_\tSpaceAfter=No\n" ^
        "3\t.\t.\tPUNCT\t.\t_\t2\tpunct\t_\t_\n\n"
      val lines = String.fields (fn c => c = #"\n") conlluPayload
      val cursor = ref lines
      fun nextLine () =
        case !cursor of
          [] => NONE
        | ln :: rest => (cursor := rest; SOME ln)
      val streamed : NlpCorpus.conllu_sentence list ref = ref []
      val () = NlpCorpus.streamConlluLines NlpLimits.defaults nextLine
        (fn sent => streamed := sent :: !streamed)
      val sents = List.rev (!streamed)
      val () = need (List.length sents = 2, "Expected 2 streamed CoNLL-U sentences")

      (* 2. NlpEval metrics: UAS/LAS, spanF1, BLEU, ROUGE *)
      val depScore = NlpEval.uasLas {gold = [goldDoc], pred = [predDoc]}
      val goldEnts = [
        {label = "PER", startToken = 0, endToken = 1},
        {label = "LOC", startToken = 4, endToken = 5}
      ]
      val predEnts = List.tabulate (Vector.length (NlpDoc.entities predDoc), fn i =>
        let val e = Vector.sub (NlpDoc.entities predDoc, i)
        in {label = #label e, startToken = #startToken e, endToken = #endToken e} end)
      val nerF1 = NlpEval.spanF1 {gold = [goldEnts], pred = [predEnts]}
      val bleu = NlpEval.corpusBleu NlpEval.defaultBleuOptions
        [(["ada", "wrote", "code", "in", "london"], [["ada", "wrote", "code", "in", "london"]])]
      val rougeL = NlpEval.rouge NlpEval.RougeL
        {hyp = ["ada", "wrote", "code"], refs = [["ada", "wrote", "code", "in", "london"]]}
      val () = need (#uas depScore >= 0.8, "Expected high UAS on trained sample")
      val () = need (#f1 nerF1 >= 0.99, "Expected exact NER spanF1 on trained sample")
      val () = need (#score bleu > 0.99 andalso #f1 rougeL > 0.7, "BLEU/ROUGE mismatch")

      (* 3. NlpRel DataFrame bridge + Rel queries *)
      val tokRel = NlpRel.tokensToRel predDoc
      val conlluRel = NlpRel.conlluToRel sents
      val conlluBack = NlpRel.relToConllu conlluRel
      val () = need (List.length conlluBack = 2, "conlluToRel/relToConllu round-trip count mismatch")

      val nounsAndVerbs =
        Rel.select
          (RelExpr.orb
            (RelExpr.eq (RelExpr.col NlpRel.colUpos, RelExpr.litStr "NOUN"),
             RelExpr.eq (RelExpr.col NlpRel.colUpos, RelExpr.litStr "VERB")))
          conlluRel
      val cCnt = RelCol.int "cnt"
      val byUpos = Rel.groupBy [RelCol.any NlpRel.colUpos] [RelExpr.Agg.count cCnt] nounsAndVerbs
      val byUposOrd = Rel.orderBy [RelExpr.Order.asc NlpRel.colUpos] byUpos
      val () = need (Rel.orderedNrows byUposOrd = 2, "Expected NOUN and VERB groups")
      val () = need (Rel.nrows tokRel = 6, "tokensToRel expected 6 rows")
    in
      print ("  CoNLL-U & Eval: streamed=" ^ Int.toString (List.length sents)
             ^ " sents, UAS=" ^ fmt2 (#uas depScore)
             ^ ", LAS=" ^ fmt2 (#las depScore)
             ^ ", spanF1=" ^ fmt2 (#f1 nerF1)
             ^ ", BLEU=" ^ fmt2 (#score bleu)
             ^ ", ROUGE-L=" ^ fmt2 (#f1 rougeL) ^ "\n");
      print ("  NlpRel: tokenRows=" ^ Int.toString (Rel.nrows tokRel)
             ^ ", conlluRows=" ^ Int.toString (Rel.nrows conlluRel)
             ^ ", groupedNounVerb=" ^ Int.toString (Rel.orderedNrows byUposOrd) ^ "\n")
    end

  fun main () : unit =
    let
      val () = print "nlp/spacy_pipeline_conllu:\n"
      val (goldDoc, predDoc) = runPipelineAndParsing ()
      val () = runConlluStreamingEvalAndRel (goldDoc, predDoc)
    in
      print "PASS nlp/spacy_pipeline_conllu\n"
    end
end

val () = SpacyPipelineConlluExample.main ()
