(* libraries: test/unit collections unicode json nlp *)
(* Unit tests for NlpCorpus, NlpEval, and NlpText (M12a). *)
structure NlpCorpusEvalTextTests =
struct
  val check = Expect.that
  val raises = Expect.raises

  structure E = NlpError
  structure L = NlpLimits
  structure S = NlpSpan
  structure D = NlpDoc
  structure C = NlpCorpus
  structure V = NlpEval
  structure T = NlpText

  fun isErr cat (E.Error {category = c, ...}) = c = cat
    | isErr _ _ = false

  fun approxEq (eps : real) (a : real, b : real) : bool =
    Real.abs (a - b) <= eps

  fun makeTmpPath (suffix : string) : string =
    "/tmp/rune_nlp_m12a_" ^ suffix

  fun withTempFile (path : string, content : string) (f : string -> unit) : unit =
    let
      val out = TextIO.openOut path
      val () = (TextIO.output (out, content); TextIO.closeOut out)
    in
      (f path before ((OS.FileSys.remove path) handle _ => ()))
      handle e => (((OS.FileSys.remove path) handle _ => ()); raise e)
    end

  fun withTempDir (dir : string, files : (string * string) list) (f : string -> unit) : unit =
    let
      val () = (OS.FileSys.mkDir dir) handle _ => ()
      fun writeFile (name, content) =
        let
          val p = OS.Path.joinDirFile {dir = dir, file = name}
          val out = TextIO.openOut p
        in
          TextIO.output (out, content);
          TextIO.closeOut out
        end
      fun cleanup () =
        (List.app (fn (name, _) =>
           (OS.FileSys.remove (OS.Path.joinDirFile {dir = dir, file = name})) handle _ => ()) files;
         (OS.FileSys.rmDir dir) handle _ => ())
    in
      (List.app writeFile files;
       f dir before cleanup ())
      handle e => (cleanup (); raise e)
    end

  fun repeatStr (k : int, s : string) : string =
    let
      val buf = CharBuf.new (k * String.size s)
      fun loop i = if i >= k then () else (CharBuf.pushString (buf, s); loop (i + 1))
    in
      loop 0;
      CharBuf.toString buf
    end

  (* ---- CoNLL-U v2 tests ---- *)

  fun testConlluV2AndDoc () =
    let
      val conllu =
        "# newdoc id = doc1\n"
        ^ "# sent_id = s1\n"
        ^ "# text = I'm going.\n"
        ^ "1-2\tI'm\t_\t_\t_\t_\t_\t_\t_\t_\n"
        ^ "1\tI\tI\tPRON\tPRP\tCase=Nom|Number=Sing\t3\tnsubj\t3:nsubj\t_\n"
        ^ "2\t'm\tbe\tAUX\tVBP\tMood=Ind|Tense=Pres\t3\taux\t3:aux\t_\n"
        ^ "3\tgoing\tgo\tVERB\tVBG\tVerbForm=Part\t0\troot\t0:root|3.1:xcomp\tSpaceAfter=No\n"
        ^ "3.1\t_\t_\tVERB\t_\t_\t_\t_\t3:xcomp\t_\n"
        ^ "4\t.\t.\tPUNCT\t.\t_\t3\tpunct\t3:punct\t_\n\n"
      val sents = C.parseConlluString L.defaults conllu
      val s0 = hd sents
      val toks = #tokens s0
      val roundTrip = C.toConlluString sents
      val sents2 = C.parseConlluString L.defaults roundTrip
      val doc = C.conlluToDoc s0
      val dToks = D.tokens doc
      val back = C.docToConllu doc
      val conlluTrailEmpty =
        "1\tHello\thello\tINTJ\t_\t_\t0\troot\t_\t_\n"
        ^ "2\tworld\tworld\tNOUN\t_\t_\t1\tdep\t_\t_\n"
        ^ "2.1\t_\t_\tVERB\t_\t_\t_\t_\t1:conj\t_\n\n"
      val docTrailEmpty = C.conlluToDoc (hd (C.parseConlluString L.defaults conlluTrailEmpty))
    in
      check ("parseConlluString parses 1 sentence with 6 lines (incl MWT and empty node)",
        List.length sents = 1 andalso Vector.length toks = 6);
      check ("sent_id and text comments preserved",
        #sentId s0 = SOME "s1" andalso #text s0 = SOME "I'm going.");
      check ("MWT 1-2 parsed",
        #id (Vector.sub (toks, 0)) = C.MultiwordId (1, 2)
        andalso #form (Vector.sub (toks, 0)) = "I'm");
      check ("empty node 3.1 parsed with enhanced deps",
        #id (Vector.sub (toks, 4)) = C.EmptyId (3, 1)
        andalso #deps (Vector.sub (toks, 4)) = [("3", "xcomp")]);
      check ("FEATS parsed on token 1",
        #feats (Vector.sub (toks, 1)) = [("Case", "Nom"), ("Number", "Sing")]);
      check ("round-trip toConlluString preserves sentence",
        List.length sents2 = 1 andalso Vector.length (#tokens (hd sents2)) = 6);
      check ("conlluToDoc produces 4 word tokens with SpaceAfter=No on 'going'",
        Vector.length dToks = 4
        andalso #form (Vector.sub (dToks, 2)) = "going"
        andalso not (#spaceAfter (Vector.sub (dToks, 2)))
        andalso D.prop (doc, "sent_id") = SOME "s1");
      check ("docToConllu reconstructs 1 sentence with 4 word tokens",
        List.length back = 1 andalso Vector.length (#tokens (hd back)) = 4);
      check ("conlluToDoc omits trailing space when sentence ends with EmptyId node",
        D.text docTrailEmpty = "Hello world")
    end

  fun testConlluStreamingAndBombs () =
    let
      val target = 100000
      val idx = ref 0
      val sentLines = [
        "# sent_id = st",
        "1\tThe\tthe\tDET\tDT\t_\t2\tdet\t_\t_",
        "2\tdog\tdog\tNOUN\tNN\t_\t3\tnsubj\t_\t_",
        "3\truns\trun\tVERB\tVBZ\t_\t0\troot\t_\t_",
        ""
      ]
      val lineIdx = ref 0
      fun pull100k () =
        if !idx >= target then NONE
        else
          let val k = !lineIdx
          in
            if k < 4 then (lineIdx := k + 1; SOME (List.nth (sentLines, k)))
            else (lineIdx := 0; idx := !idx + 1; SOME "")
          end
      val seen = ref 0
      val () = C.streamConlluLines L.defaults pull100k (fn _ => seen := !seen + 1)

      val filePath = makeTmpPath "conllu.conllu"
      val fileContent =
        "# sent_id = f1\n1\thi\thi\tINTJ\t_\t_\t0\troot\t_\t_\n\n"
        ^ "# sent_id = f2\n1\tbye\tbye\tINTJ\t_\t_\t0\troot\t_\t_\n"
      val fileCount = ref 0
      val () =
        withTempFile (filePath, fileContent) (fn p =>
          C.streamConlluFile L.defaults p (fn _ => fileCount := !fileCount + 1))

      (* 500k feat bomb *)
      val featBomb = "1\ta\ta\tNOUN\t_\t" ^ repeatStr (500000, "a=1|") ^ "z=1\t0\troot\t_\t_\n"
      (* 500k head bomb *)
      val headBomb = "1\ta\ta\tNOUN\t_\t_\t500000\troot\t_\t_\n"
    in
      check ("streamConlluLines streams 100,000 sentences in O(1) memory",
        !seen = target);
      check ("streamConlluFile streams 2 sentences from disk",
        !fileCount = 2);
      raises ("CoNLL-U 500k FEATS bomb rejected pre-allocation", isErr E.LimitExceeded, fn () =>
        C.parseConlluString L.strict featBomb);
      raises ("CoNLL-U 500k HEAD bomb rejected", isErr E.LimitExceeded, fn () =>
        C.parseConlluString L.defaults headBomb)
    end

  (* ---- CoNLL-2003, PTB, JSONL, TSV ---- *)

  fun testConll2003PtbJsonlTsv () =
    let
      val conll2003Str =
        "-DOCSTART- -X- -X- O\n\n"
        ^ "John NNP B-NP B-PER\n"
        ^ "Smith NNP I-NP I-PER\n"
        ^ "lives VBZ B-VP O\n"
        ^ "in IN B-PP O\n"
        ^ "Paris NNP B-NP B-LOC\n\n"
      val c2003 = C.parseConll2003String L.defaults conll2003Str
      val doc = C.conll2003ToDoc (hd c2003)
      val c2003Path = makeTmpPath "ner.conll"
      val c2003FileCnt = ref 0
      val () =
        withTempFile (c2003Path, conll2003Str) (fn p =>
          C.streamConll2003File L.defaults p (fn _ => c2003FileCnt := !c2003FileCnt + 1))

      val ptbStr =
        "; comment line\n"
        ^ "(S (NP (DT The) (NN cat))\n   (VP (VBD sat)))\n"
        ^ "(S (NP (NN Dogs)) (VP (VBP bark)))\n"
      val ptbTrees = C.parsePtbCorpus L.defaults ptbStr
      val ptbPath = makeTmpPath "trees.ptb"
      val ptbFileCnt = ref 0
      val () =
        withTempFile (ptbPath, ptbStr) (fn p =>
          C.streamPtbFile L.defaults p (fn _ => ptbFileCnt := !ptbFileCnt + 1))
      val deepPtb = repeatStr (1000, "(S ") ^ "(NN x)" ^ repeatStr (1000, ")")

      val jsonlPath = makeTmpPath "data.jsonl"
      val jsonlStr = "{\"id\":1,\"ok\":true}\n\n{\"id\":2,\"ok\":false}\n"
      val jsonVals = ref []
      val () =
        withTempFile (jsonlPath, jsonlStr) (fn p =>
          C.streamJsonlFile L.defaults p (fn v => jsonVals := v :: !jsonVals))

      val tsvPath = makeTmpPath "data.tsv"
      val tsvStr = "col1\tcol2\tcol3\na\t\tc\n1\t2\t3\n"
      val tsvRows = ref []
      val () =
        withTempFile (tsvPath, tsvStr) (fn p =>
          C.streamTsvFile L.defaults {hasHeader = true} p (fn r => tsvRows := r :: !tsvRows))
    in
      check ("parseConll2003String skips -DOCSTART- and parses 1 sentence of 5 tokens",
        List.length c2003 = 1 andalso Vector.length (hd c2003) = 5);
      check ("conll2003ToDoc extracts PER and LOC entities",
        Vector.length (D.entities doc) = 2
        andalso #label (Vector.sub (D.entities doc, 0)) = "PER"
        andalso #label (Vector.sub (D.entities doc, 1)) = "LOC");
      check ("streamConll2003File reads 1 sentence", !c2003FileCnt = 1);
      check ("parsePtbCorpus and streamPtbFile parse 2 trees",
        List.length ptbTrees = 2 andalso !ptbFileCnt = 2);
      raises ("PTB deep nesting bomb rejected", isErr E.LimitExceeded, fn () =>
        C.parsePtbCorpus L.strict deepPtb);
      check ("streamJsonlFile decodes 2 JSON objects",
        List.length (!jsonVals) = 2);
      check ("streamTsvFile skips header and preserves empty tab cells",
        List.rev (!tsvRows) = [["a", "", "c"], ["1", "2", "3"]])
    end

  (* ---- WordNet fixture ---- *)

  fun testWordNet () =
    let
      val wnDir = makeTmpPath "wndir"
      val idxNoun =
        "  1 WordNet fixture\n"
        ^ "animal n 1 1 ~ 1 0 00000100\n"
        ^ "dog n 1 2 @ ~ 1 0 00000200\n"
        ^ "poodle n 1 1 @ 1 0 00000300\n"
      val dataNoun =
        "  1 WordNet fixture\n"
        ^ "00000100 05 n 01 animal 0 001 ~ 00000200 n 0000 | a living organism\n"
        ^ "00000200 05 n 02 dog 0 domestic_dog 0 002 @ 00000100 n 0000 ~ 00000300 n 0000 | a canine\n"
        ^ "00000300 05 n 01 poodle 0 001 @ 00000200 n 0000 | a curly-haired dog\n"
      val nounExc = "geese goose\n"
      val idxVerb = "run v 1 0 1 0 00000400\n"
      val dataVerb = "00000400 38 v 01 run 0 000 | move fast by using one's feet\n"
      val verbExc = "ran run\nwent go\n"
      val wnRef = ref NONE
      val () =
        withTempDir (wnDir, [
          ("index.noun", idxNoun),
          ("data.noun", dataNoun),
          ("noun.exc", nounExc),
          ("index.verb", idxVerb),
          ("data.verb", dataVerb),
          ("verb.exc", verbExc)
        ]) (fn dir => wnRef := SOME (C.loadWordNetDir L.defaults dir))
      val wn = valOf (!wnRef)
      val dogSyns = C.wordnetLookup wn (C.WnNoun, "dog")
      val dogHypers = C.hypernyms wn (hd dogSyns)
      val dogHypos = C.hyponyms wn (hd dogSyns)
      val morphy = C.toMorphyLookup wn
      val wnDataOnly = C.loadWordNetStrings L.strict {
        nounIndex = "",
        nounData =
          "00000010 05 n 01 bank 0 000 | financial institution\n"
          ^ "00000020 05 n 01 bank 0 000 | sloping land beside water\n",
        nounExc = "", verbIndex = "", verbData = "", verbExc = "",
        adjIndex = "", adjData = "", adjExc = "", advIndex = "", advData = "", advExc = ""
      }
      val bankSyns = C.wordnetLookup wnDataOnly (C.WnNoun, "bank")
    in
      check ("wordnetLookup finds dog synset",
        List.length dogSyns = 1 andalso #words (hd dogSyns) = ["dog", "domestic_dog"]);
      check ("hypernyms resolves dog -> animal",
        List.length dogHypers = 1 andalso #words (hd dogHypers) = ["animal"]);
      check ("hyponyms resolves dog -> poodle",
        List.length dogHypos = 1 andalso #words (hd dogHypos) = ["poodle"]);
      check ("wordnetExceptions resolves geese -> goose and went -> go",
        C.wordnetExceptions wn (C.WnNoun, "geese") = ["goose"]
        andalso C.wordnetExceptions wn (C.WnVerb, "went") = ["go"]);
      check ("toMorphyLookup works across noun and verb",
        #lookup morphy ("n", "dog")
        andalso #lookup morphy ("verb", "run")
        andalso not (#lookup morphy ("n", "unicorn")));
      check ("data-only WordNet fallback retains all synsets for polysemous lemma",
        List.length bankSyns = 2
        andalso List.map #offset bankSyns = [10, 20])
    end

  (* ---- NlpEval tests ---- *)

  fun testEvalMetrics () =
    let
      val hyp = ["the", "cat", "is", "on", "the", "mat"]
      val ref1 = ["the", "cat", "is", "on", "the", "mat"]
      val bleuPerfect = V.corpusBleu {maxOrder = 4, smoothing = V.None, effectiveOrder = false} [(hyp, [ref1])]
      val bleuShort = V.corpusBleu {maxOrder = 4, smoothing = V.None, effectiveOrder = false}
        [(["the", "cat", "is", "on"], [ref1])]
      val bleuFloor = V.sentenceBleu {maxOrder = 4, smoothing = V.Floor 0.1, effectiveOrder = true}
        {hyp = ["the", "cat", "sat", "here"], refs = [ref1]}
      val bleuAddK = V.sentenceBleu {maxOrder = 4, smoothing = V.AddK 1.0, effectiveOrder = true}
        {hyp = ["the", "cat", "sat", "here"], refs = [ref1]}
      val bleuNul = V.corpusBleu {maxOrder = 2, smoothing = V.None, effectiveOrder = false}
        [(["a\000b", "c"], [["a", "b\000c"]])]
      val bleuFloorBig = V.corpusBleu {maxOrder = 2, smoothing = V.Floor 5.0, effectiveOrder = false}
        [(["a", "b"], [["a", "c"]])]
      val bigSeq = List.tabulate (800, fn i => Int.toString (i mod 10))
      val bigStr = CharVector.tabulate (800, fn i => Char.chr (97 + i mod 26))
      val werCorpusBig = V.werCorpus [(bigSeq, bigSeq)]
      val spNulMismatch = V.spanF1 {
        gold = [[{label = "A\0001", startToken = 2, endToken = 3}]],
        pred = [[{label = "A", startToken = 12, endToken = 3}]]
      }
      val spNulMatch = V.spanF1 {
        gold = [[{label = "A\0001", startToken = 2, endToken = 3}]],
        pred = [[{label = "A\0001", startToken = 2, endToken = 3}]]
      }

      val chrfPerfect = V.chrf V.defaultChrfOptions [("hello world", ["hello world"])]
      val chrfPP = V.chrf V.defaultChrfPlusPlusOptions [("the cat sat", ["the cat on"])]

      val r1 = V.rouge V.Rouge1 {hyp = ["a", "b", "c"], refs = [["a", "b", "d"]]}
      val r2 = V.rouge V.Rouge2 {hyp = ["a", "b", "c"], refs = [["a", "b", "d"]]}
      val rL = V.rouge V.RougeL {hyp = ["a", "x", "b", "y", "c"], refs = [["a", "b", "c"]]}

      val werRes = V.wer {ref = ["the", "cat", "sat"], hyp = ["the", "dog", "sat", "now"]}
      val cerRes = V.cer {ref = "kitten", hyp = "sitting"}

      val clsRep = V.classificationMetrics {
        gold = ["pos", "pos", "neg", "neg"],
        pred = ["pos", "neg", "neg", "neg"]
      }

      val spF1 = V.spanF1 {
        gold = [[{label = "PER", startToken = 0, endToken = 2},
                 {label = "LOC", startToken = 3, endToken = 4}]],
        pred = [[{label = "PER", startToken = 0, endToken = 2},
                 {label = "ORG", startToken = 3, endToken = 4}]]
      }

      val goldConllu = C.parseConlluString L.defaults
        "1-2\tI'm\t_\t_\t_\t_\t_\t_\t_\t_\n1\tI\t_\tPRON\t_\t_\t2\tnsubj\t_\t_\n2\tgo\t_\tVERB\t_\t_\t0\troot\t_\t_\n\n"
      val predConllu = C.parseConlluString L.defaults
        "1\tI\t_\tPRON\t_\t_\t2\tobj\t_\t_\n2\tgo\t_\tVERB\t_\t_\t0\troot\t_\t_\n\n"
      val depRes = V.uasLasConllu {gold = goldConllu, pred = predConllu}

      val ppl = V.perplexity [0.25, 0.25, 0.25, 0.25]
    in
      check ("BLEU exact match = 1.0", approxEq 1e~9 (#score bleuPerfect, 1.0));
      check ("BLEU brevity penalty < 1.0 for shorter hyp",
        #brevityPenalty bleuShort < 1.0 andalso #score bleuShort < 1.0 andalso #score bleuShort > 0.5);
      check ("BLEU Floor and AddK smooth missing higher n-grams",
        #score bleuFloor > 0.0 andalso #score bleuAddK > 0.0);
      check ("BLEU length-prefixed n-grams prevent NUL-byte token collisions",
        approxEq 1e~9 (#score bleuNul, 0.0)
        andalso List.all (fn p => approxEq 1e~9 (p, 0.0)) (#precisions bleuNul));
      check ("BLEU Floor eps precision is clamped to <= 1.0",
        #score bleuFloorBig <= 1.0
        andalso List.all (fn p => p <= 1.0) (#precisions bleuFloorBig));
      check ("chrF exact = 1.0 and chrF++ in (0, 1)",
        approxEq 1e~9 (chrfPerfect, 1.0) andalso chrfPP > 0.0 andalso chrfPP < 1.0);
      check ("ROUGE-1, ROUGE-2, ROUGE-L exact values",
        approxEq 1e~9 (#f1 r1, 2.0 / 3.0)
        andalso approxEq 1e~9 (#f1 r2, 0.5)
        andalso approxEq 1e~9 (#recall rL, 1.0)
        andalso approxEq 1e~9 (#precision rL, 0.6));
      check ("WER counts S=1, I=1, D=0, H=2, N=3",
        #substitutions (#counts werRes) = 1
        andalso #insertions (#counts werRes) = 1
        andalso #deletions (#counts werRes) = 0
        andalso #hits (#counts werRes) = 2
        andalso approxEq 1e~9 (#rate werRes, 2.0 / 3.0));
      check ("CER kitten -> sitting = 3/6 = 0.5",
        approxEq 1e~9 (#rate cerRes, 0.5));
      check ("classificationMetrics computes accuracy 0.75 and kappa 0.5",
        approxEq 1e~9 (#accuracy clsRep, 0.75)
        andalso approxEq 1e~9 (#kappa clsRep, 0.5)
        andalso Vector.length (#labels clsRep) = 2);
      check ("spanF1 exact match P=0.5 R=0.5 F1=0.5",
        approxEq 1e~9 (#precision spF1, 0.5)
        andalso approxEq 1e~9 (#recall spF1, 0.5)
        andalso approxEq 1e~9 (#f1 spF1, 0.5));
      check ("spanF1 handles NUL bytes in entity labels without key collisions",
        approxEq 1e~9 (#f1 spNulMismatch, 0.0)
        andalso approxEq 1e~9 (#f1 spNulMatch, 1.0));
      check ("werCorpus handles long utterance in linear space",
        approxEq 1e~9 (#rate werCorpusBig, 0.0)
        andalso #hits (#counts werCorpusBig) = 800);
      raises ("wer rejects quadratic DP matrix bomb", isErr E.LimitExceeded, fn () =>
        ignore (V.wer {ref = bigSeq, hyp = bigSeq}));
      raises ("cer rejects quadratic DP matrix bomb", isErr E.LimitExceeded, fn () =>
        ignore (V.cer {ref = bigStr, hyp = bigStr}));
      check ("uasLasConllu ignores MWT and gives UAS=1.0 LAS=0.5",
        approxEq 1e~9 (#uas depRes, 1.0)
        andalso approxEq 1e~9 (#las depRes, 0.5)
        andalso #totalTokens depRes = 2);
      check ("perplexity([0.25,...]) = 4.0",
        approxEq 1e~9 (ppl, 4.0))
    end

  (* ---- NlpText tests ---- *)

  fun testKeywordsAndSummarizers () =
    let
      val doc =
        "Natural language processing enables computers to understand human language. "
        ^ "Statistical natural language processing models learn patterns from large corpora. "
        ^ "Modern parsers and taggers rely on clean linguistic corpora for evaluation. "
        ^ "Meanwhile, sunny weather helps outdoor runners enjoy morning exercise."
      val rakeRes = T.rake T.defaultRakeOptions doc
      val trKw = T.textRankKeywords T.defaultTextRankKeywordOptions doc
      val trSum = T.textRankSummarize {language = "en", damping = 0.85, maxIter = 100, tol = 1e~6, topK = 2} doc
      val lrSum = T.lexRankSummarize {language = "en", damping = 0.85, maxIter = 100, tol = 1e~6, topK = 2} doc
    in
      check ("RAKE extracts multi-word NLP keyphrases",
        not (List.null rakeRes)
        andalso List.exists (fn (k : T.keyword) =>
          String.isSubstring "language" (#phrase k) orelse String.isSubstring "processing" (#phrase k)) rakeRes);
      check ("TextRank extracts keywords",
        not (List.null trKw) andalso #score (hd trKw) > 0.0);
      check ("TextRank summarizes top 2 sentences avoiding off-topic last sentence",
        List.length trSum = 2
        andalso List.all (fn (s : T.ranked_sentence) => #index s < 3) trSum);
      check ("RAKE topK = 0 returns empty list immediately",
        List.null (T.rake {language = "en", minWords = 1, maxWords = 4, topK = 0} doc));
      check ("LexRank summarizes top 2 sentences avoiding off-topic last sentence",
        List.length lrSum = 2
        andalso List.all (fn (s : T.ranked_sentence) => #index s < 3) lrSum)
    end

  fun testClassifiersAndVader () =
    let
      val trainData = [
        (["win", "free", "cash", "prize", "now"], "spam"),
        (["claim", "free", "money", "offer"], "spam"),
        (["urgent", "prize", "winner", "click"], "spam"),
        (["project", "meeting", "schedule", "tomorrow"], "work"),
        (["review", "pull", "request", "tests"], "work"),
        (["quarterly", "budget", "report", "slides"], "work"),
        (["goal", "scored", "match", "championship"], "sports"),
        (["team", "won", "final", "game"], "sports"),
        (["player", "coach", "training", "match"], "sports")
      ]
      val mnb = T.trainNaiveBayes T.defaultNbOptions trainData
      val cnb = T.trainNaiveBayes {variant = T.Complement, alpha = 1.0, fitPrior = true} trainData
      val logm = T.trainLogistic T.defaultLogisticOptions trainData

      val vPos = T.sentimentVader "This book is VERY GOOD!!!"
      val vBase = T.sentimentVader "This book is good."
      val vNeg = T.sentimentVader "This book is not good."
      val vBut = T.sentimentVader "The plot was good, but the ending was terrible!"
      val vCaps = T.sentimentVader "The movie was AMAZING and brilliant :)"
      val vSad = T.sentimentVader "Awful, broken, and horrible waste :("
      val vNeu = T.sentimentVader "The table sits in the room."
      val vEmpty = T.sentimentVader ""
    in
      check ("Multinomial NB predicts spam, work, sports",
        #label (T.predictNaiveBayes mnb ["free", "prize"]) = "spam"
        andalso #label (T.predictNaiveBayes mnb ["meeting", "report"]) = "work"
        andalso #label (T.predictNaiveBayes mnb ["team", "match"]) = "sports");
      check ("Complement NB predicts spam, work, sports",
        #label (T.predictNaiveBayes cnb ["free", "cash"]) = "spam"
        andalso #label (T.predictNaiveBayes cnb ["budget", "meeting"]) = "work"
        andalso #label (T.predictNaiveBayes cnb ["championship", "game"]) = "sports");
      check ("L2 TF-IDF Logistic Regression predicts spam, work, sports with > 0.5 prob",
        let
          val p1 = T.predictLogistic logm ["win", "free", "prize"]
          val p2 = T.predictLogistic logm ["meeting", "schedule", "report"]
          val p3 = T.predictLogistic logm ["team", "won", "match"]
        in
          #label p1 = "spam" andalso #score p1 > 0.5
          andalso #label p2 = "work" andalso #score p2 > 0.5
          andalso #label p3 = "sports" andalso #score p3 > 0.5
        end);
      check ("VADER booster + caps + exclamation amplifies positive compound",
        #compound vPos > #compound vBase andalso #compound vBase > 0.3);
      check ("VADER negation flips 'not good' negative",
        #compound vNeg < ~0.2);
      check ("VADER contrastive 'but' weights post-but clause more strongly",
        #compound vBut < 0.0);
      check ("VADER handles emoticons and strong positive/negative",
        #compound vCaps > 0.7 andalso #compound vSad < ~0.7);
      check ("VADER recognizes uppercase emoticons (:D, :-D, :P, xD, D:)",
        #compound (T.sentimentVader ":D") > 0.4
        andalso #compound (T.sentimentVader ":-D") > 0.4
        andalso #compound (T.sentimentVader ":P") > 0.2
        andalso #compound (T.sentimentVader "xD") > 0.4
        andalso #compound (T.sentimentVader "D:") < ~0.4);
      check ("VADER boosts 'never so/this ...' idioms instead of no-op or negating",
        #compound (T.sentimentVader "never so good") > #compound (T.sentimentVader "so good")
        andalso #compound (T.sentimentVader "never so very good") > #compound (T.sentimentVader "so very good"));
      check ("VADER neutral and empty cases",
        approxEq 1e~9 (#compound vNeu, 0.0)
        andalso approxEq 1e~9 (#neu vNeu, 1.0)
        andalso approxEq 1e~9 (#compound vEmpty, 0.0))
    end

  fun testSigExamples () =
    let
      val c1 = C.conlluIdToString (C.MultiwordId (1, 2)) = "1-2"
      val c2 = List.length (C.parseConlluString L.defaults "1\tdog\tdog\tNOUN\t_\t_\t0\troot\t_\t_\n\n") = 1
      val c3 = Vector.length (D.tokens (C.conlluToDoc (hd (C.parseConlluString L.defaults "1\thi\thi\tINTJ\t_\t_\t0\troot\t_\t_\n")))) = 1
      val c4 = List.length (C.parseConll2003String L.defaults "EU NNP B-NP B-ORG\n\n") = 1
      val c5 = List.length (C.parsePtbCorpus L.defaults "(S (NN dogs)) (S (NN cats))") = 2
      val wn = C.loadWordNetStrings L.strict {
        nounIndex = "dog n 1 0 1 0 00000001\n",
        nounData = "00000001 05 n 01 dog 0 000 | a canine\n",
        nounExc = "", verbIndex = "", verbData = "", verbExc = "",
        adjIndex = "", adjData = "", adjExc = "", advIndex = "", advData = "", advExc = ""
      }
      val c6 = #offset (hd (C.wordnetLookup wn (C.WnNoun, "dog"))) = 1
      val c7 = #lookup (C.toMorphyLookup wn) ("n", "dog")

      val e1 = #score (V.corpusBleu V.defaultBleuOptions [(["a", "b", "c", "d"], [["a", "b", "c", "d"]])]) > 0.99
      val e2 = #score (V.sentenceBleu V.defaultBleuOptions {hyp = ["hi"], refs = [["hi"]]}) > 0.99
      val e3 = V.chrf V.defaultChrfOptions [("hello world", ["hello world"])] > 0.99
      val e4 = #f1 (V.rouge V.RougeL {hyp = ["a", "b", "c"], refs = [["a", "b", "c"]]}) > 0.99
      val e5 = #substitutions (#counts (V.wer {ref = ["the", "cat"], hyp = ["the", "dog"]})) = 1
      val e6 = Real.abs (#rate (V.cer {ref = "cat", hyp = "car"}) - (1.0 / 3.0)) < 1e~9
      val e7 = #kappa (V.classificationMetrics {gold = ["A", "B"], pred = ["A", "B"]}) > 0.99
      val e8 = Real.abs (V.perplexity [0.5, 0.5] - 2.0) < 1e~9

      val t1 = not (List.null (T.rake T.defaultRakeOptions "Linear algebra and natural language processing algorithms."))
      val t2 = not (List.null (T.textRankKeywords T.defaultTextRankKeywordOptions "Graph algorithms rank keywords in natural language documents."))
      val t3 = List.length (T.textRankSummarize T.defaultSummarizeOptions "Cats sleep. Cats purr softly. Dogs run outside.") >= 2
      val t4 = List.length (T.lexRankSummarize T.defaultSummarizeOptions "NLP parses text. Text parsing helps search. Weather is sunny.") >= 2
      val t5 = #compound (T.sentimentVader "This is VERY good!!") > 0.5
    in
      check ("all signature Example claims pass",
        c1 andalso c2 andalso c3 andalso c4 andalso c5 andalso c6 andalso c7
        andalso e1 andalso e2 andalso e3 andalso e4 andalso e5 andalso e6 andalso e7 andalso e8
        andalso t1 andalso t2 andalso t3 andalso t4 andalso t5)
    end

  val tests =
    Test.describe "nlp/corpus-eval-text"
      [Test.it "conllu-v2-and-doc" testConlluV2AndDoc,
       Test.it "conllu-100k-streaming-and-bombs" testConlluStreamingAndBombs,
       Test.it "conll2003-ptb-jsonl-tsv" testConll2003PtbJsonlTsv,
       Test.it "wordnet-dir-and-morphy" testWordNet,
       Test.it "eval-metrics" testEvalMetrics,
       Test.it "text-rake-textrank-lexrank" testKeywordsAndSummarizers,
       Test.it "text-nb-logistic-vader" testClassifiersAndVader,
       Test.it "signature-examples" testSigExamples]
end

structure NlpCorpusEvalTextMain =
  Main (struct val name = "nlp/corpus-eval-text" val tests = NlpCorpusEvalTextTests.tests end)
val () = NlpCorpusEvalTextMain.main ()
