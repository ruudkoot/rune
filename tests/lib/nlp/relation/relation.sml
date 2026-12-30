(* libraries: test/unit collections relation nlp nlp/morph nlp/speech nlp/relation *)
(* Unit tests for lib/nlp/relation: NlpRel column witnesses, bidirectional bridges,
   relational joins and groupBy over Rel.t, round-trips, and error checks. *)
structure NlpRelTests =
struct
  val check = Expect.that
  val raises = Expect.raises

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~6 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun isNlpFormat (e : exn) : bool =
    case e of
      NlpError.Error {category = NlpError.Format, ...} => true
    | _ => false

  fun isNlpLimit (e : exn) : bool =
    case e of
      NlpError.Error {category = NlpError.LimitExceeded, ...} => true
    | _ => false

  (* ---- 1. All 27 Column Witnesses ---- *)
  fun testColumnWitnesses () =
    let
      val pairs = [
        (RelCol.name NlpRel.colDocId, "doc_id", RelCol.kind NlpRel.colDocId, RelCol.KInt),
        (RelCol.name NlpRel.colSentId, "sent_id", RelCol.kind NlpRel.colSentId, RelCol.KInt),
        (RelCol.name NlpRel.colTokenId, "token_id", RelCol.kind NlpRel.colTokenId, RelCol.KInt),
        (RelCol.name NlpRel.colForm, "form", RelCol.kind NlpRel.colForm, RelCol.KString),
        (RelCol.name NlpRel.colLemma, "lemma", RelCol.kind NlpRel.colLemma, RelCol.KString),
        (RelCol.name NlpRel.colUpos, "upos", RelCol.kind NlpRel.colUpos, RelCol.KString),
        (RelCol.name NlpRel.colXpos, "xpos", RelCol.kind NlpRel.colXpos, RelCol.KString),
        (RelCol.name NlpRel.colFeats, "feats", RelCol.kind NlpRel.colFeats, RelCol.KString),
        (RelCol.name NlpRel.colHead, "head", RelCol.kind NlpRel.colHead, RelCol.KInt),
        (RelCol.name NlpRel.colDeprel, "deprel", RelCol.kind NlpRel.colDeprel, RelCol.KString),
        (RelCol.name NlpRel.colStartByte, "start_byte", RelCol.kind NlpRel.colStartByte, RelCol.KInt),
        (RelCol.name NlpRel.colEndByte, "end_byte", RelCol.kind NlpRel.colEndByte, RelCol.KInt),
        (RelCol.name NlpRel.colLabel, "label", RelCol.kind NlpRel.colLabel, RelCol.KString),
        (RelCol.name NlpRel.colScore, "score", RelCol.kind NlpRel.colScore, RelCol.KReal),
        (RelCol.name NlpRel.colTerm, "term", RelCol.kind NlpRel.colTerm, RelCol.KString),
        (RelCol.name NlpRel.colNgram, "ngram", RelCol.kind NlpRel.colNgram, RelCol.KString),
        (RelCol.name NlpRel.colCount, "count", RelCol.kind NlpRel.colCount, RelCol.KInt),
        (RelCol.name NlpRel.colTfidf, "tfidf", RelCol.kind NlpRel.colTfidf, RelCol.KReal),
        (RelCol.name NlpRel.colLang, "lang", RelCol.kind NlpRel.colLang, RelCol.KString),
        (RelCol.name NlpRel.colScript, "script", RelCol.kind NlpRel.colScript, RelCol.KString),
        (RelCol.name NlpRel.colValid, "valid", RelCol.kind NlpRel.colValid, RelCol.KBool),
        (RelCol.name NlpRel.colSuggestions, "suggestions", RelCol.kind NlpRel.colSuggestions, RelCol.KString),
        (RelCol.name NlpRel.colSegmentId, "segment_id", RelCol.kind NlpRel.colSegmentId, RelCol.KInt),
        (RelCol.name NlpRel.colStartSec, "start_sec", RelCol.kind NlpRel.colStartSec, RelCol.KReal),
        (RelCol.name NlpRel.colEndSec, "end_sec", RelCol.kind NlpRel.colEndSec, RelCol.KReal),
        (RelCol.name NlpRel.colSpeaker, "speaker", RelCol.kind NlpRel.colSpeaker, RelCol.KString),
        (RelCol.name NlpRel.colText, "text", RelCol.kind NlpRel.colText, RelCol.KString)
      ]
    in
      check ("all 27 NlpRel column witnesses have expected names and kinds",
        List.all (fn (n1, n2, k1, k2) => n1 = n2 andalso k1 = k2) pairs)
    end

  (* ---- 2. NlpDoc.t <-> Rel.t & CoNLL-U <-> Rel.t Round-Trips ---- *)
  fun testDocAndConlluRoundTrips () =
    let
      val raw = "The cat sat. Dogs run!"
      val t0 : NlpDoc.token = {
        id = 1, form = "The", span = NlpSpan.byteSpan (0, 3),
        lemma = SOME "the", upos = SOME "DET", xpos = SOME "DT",
        feats = [("Definite", "Def"), ("PronType", "Art")],
        head = SOME 2, deprel = SOME "det", spaceAfter = true
      }
      val t1 : NlpDoc.token = {
        id = 2, form = "cat", span = NlpSpan.byteSpan (4, 7),
        lemma = SOME "cat", upos = SOME "NOUN", xpos = SOME "NN",
        feats = [("Number", "Sing")],
        head = SOME 3, deprel = SOME "nsubj", spaceAfter = true
      }
      val t2 : NlpDoc.token = {
        id = 3, form = "sat", span = NlpSpan.byteSpan (8, 11),
        lemma = SOME "sit", upos = SOME "VERB", xpos = SOME "VBD",
        feats = [("Tense", "Past")],
        head = SOME 0, deprel = SOME "root", spaceAfter = false
      }
      val t3 : NlpDoc.token = {
        id = 4, form = ".", span = NlpSpan.byteSpan (11, 12),
        lemma = SOME ".", upos = SOME "PUNCT", xpos = SOME ".",
        feats = [], head = SOME 3, deprel = SOME "punct", spaceAfter = true
      }
      val t4 : NlpDoc.token = {
        id = 1, form = "Dogs", span = NlpSpan.byteSpan (13, 17),
        lemma = SOME "dog", upos = SOME "NOUN", xpos = SOME "NNS",
        feats = [("Number", "Plur")],
        head = SOME 2, deprel = SOME "nsubj", spaceAfter = true
      }
      val t5 : NlpDoc.token = {
        id = 2, form = "run", span = NlpSpan.byteSpan (18, 21),
        lemma = SOME "run", upos = SOME "VERB", xpos = SOME "VBP",
        feats = [], head = SOME 0, deprel = SOME "root", spaceAfter = false
      }
      val t6 : NlpDoc.token = {
        id = 3, form = "!", span = NlpSpan.byteSpan (21, 22),
        lemma = SOME "!", upos = SOME "PUNCT", xpos = SOME ".",
        feats = [], head = SOME 2, deprel = SOME "punct", spaceAfter = false
      }
      val doc = NlpDoc.fromTokens {
        text = raw,
        tokens = Vector.fromList [t0, t1, t2, t3, t4, t5, t6],
        sentences = Vector.fromList [
          {startToken = 0, endToken = 4, span = NlpSpan.byteSpan (0, 12)},
          {startToken = 4, endToken = 7, span = NlpSpan.byteSpan (13, 22)}
        ]
      }
      val docRel = NlpRel.tokensToRel doc
      val docBack = NlpRel.relToDoc docRel

      (* Minimal Rel.t without spans tests synthesized spans and space_after *)
      val synthRel = Rel.fromColumns [
        RelCol.fromList NlpRel.colForm ["Hello", "Rune", "!"],
        RelCol.fromList (RelCol.bool "space_after") [true, false, false]
      ]
      val synthDoc = NlpRel.relToDoc synthRel

      (* CoNLL-U v2 with MWT (1-2) and empty node (2.1) *)
      val conlluInput =
        "# sent_id = s1\n"
        ^ "# text = Al park\n"
        ^ "1-2\tAl\t_\t_\t_\t_\t_\t_\t_\t_\n"
        ^ "1\ta\ta\tADP\tE\t_\t3\tcase\t3:case\t_\n"
        ^ "2\til\til\tDET\tRD\tDefinite=Def\t3\tdet\t3:det\t_\n"
        ^ "2.1\tgo\tgo\tVERB\tV\t_\t_\t_\t0:root\tCopyOf=1\n"
        ^ "3\tpark\tpark\tNOUN\tS\tNumber=Sing\t0\troot\t0:root\tSpaceAfter=No\n\n"
        ^ "# sent_id = s2\n"
        ^ "# text = Bye\n"
        ^ "1\tBye\tbye\tINTJ\t_\t_\t0\troot\t_\t_\n\n"
      val conlluSents = NlpCorpus.parseConlluString NlpLimits.defaults conlluInput
      val conlluRel = NlpRel.conlluToRel conlluSents
      val conlluBack = NlpRel.relToConllu conlluRel
      val docFromConllu = NlpRel.relToDoc conlluRel
    in
      check ("tokensToRel has 7 rows and expected schema",
        Rel.nrows docRel = 7
        andalso Rel.hasCol (docRel, "sent_id")
        andalso Rel.hasCol (docRel, "token_id")
        andalso Rel.hasCol (docRel, "form")
        andalso Rel.hasCol (docRel, "lemma")
        andalso Rel.hasCol (docRel, "upos")
        andalso Rel.hasCol (docRel, "feats")
        andalso Rel.hasCol (docRel, "head")
        andalso Rel.hasCol (docRel, "deprel")
        andalso Rel.hasCol (docRel, "start_byte")
        andalso Rel.hasCol (docRel, "end_byte"));
      check ("relToDoc round-trips text, tokens, spans, feats, and sentences",
        NlpDoc.text docBack = raw
        andalso Vector.length (NlpDoc.tokens docBack) = 7
        andalso Vector.length (NlpDoc.sentences docBack) = 2
        andalso NlpDoc.tokens docBack = NlpDoc.tokens doc
        andalso NlpDoc.sentences docBack = NlpDoc.sentences doc);
      check ("relToDoc synthesizes text and spans when start_byte/end_byte absent",
        NlpDoc.text synthDoc = "Hello Rune!"
        andalso Vector.length (NlpDoc.tokens synthDoc) = 3
        andalso #span (Vector.sub (NlpDoc.tokens synthDoc, 1)) = NlpSpan.byteSpan (6, 10));
      check ("conlluToRel -> relToConllu lossless round-trip including MWT and empty node",
        Rel.nrows conlluRel = 6
        andalso List.length conlluBack = 2
        andalso NlpCorpus.toConlluString conlluBack = NlpCorpus.toConlluString conlluSents);
      check ("relToDoc filters MWT/Empty rows from conlluToRel cleanly",
        Vector.length (NlpDoc.tokens docFromConllu) = 4
        andalso Vector.length (NlpDoc.sentences docFromConllu) = 2)
    end

  (* ---- 3. Entities, TF-IDF, N-grams, LangDetect, Hunspell & SpeechTranscript ---- *)
  fun testAllRemainingBridges () =
    let
      val raw = "Alice met Bob in Paris."
      val tokForms = [("Alice", 0, 5), ("met", 6, 9), ("Bob", 10, 13), ("in", 14, 16), ("Paris", 17, 22), (".", 22, 23)]
      val tokVec = Vector.fromList (List.tabulate (List.length tokForms, fn i =>
        let val (f, sb, eb) = List.nth (tokForms, i)
        in {
          id = i + 1, form = f, span = NlpSpan.byteSpan (sb, eb),
          lemma = NONE, upos = NONE, xpos = NONE, feats = [],
          head = NONE, deprel = NONE, spaceAfter = (i < 4)
        } : NlpDoc.token
        end))
      val doc = NlpDoc.withEntities (Vector.fromList [
        {label = "PER", startToken = 0, endToken = 1, span = NlpSpan.byteSpan (0, 5), score = 0.98},
        {label = "PER", startToken = 2, endToken = 3, span = NlpSpan.byteSpan (10, 13), score = 0.95},
        {label = "LOC", startToken = 4, endToken = 5, span = NlpSpan.byteSpan (17, 22), score = 0.99}
      ]) (NlpDoc.fromTokens {
        text = raw,
        tokens = tokVec,
        sentences = Vector.fromList [{startToken = 0, endToken = 6, span = NlpSpan.byteSpan (0, 23)}]
      })
      val entRel = NlpRel.entitiesToRel doc

      val (tfidfModel, tfidfMat) =
        NlpStats.fitTransformTfidf NlpStats.defaultTfidfOptions
          [["cat", "sat"], ["cat", "ran"], ["dog", "ran"]]
      val tfidfRel = NlpRel.tfidfToRel (tfidfModel, tfidfMat)

      val ngramRel = NlpRel.ngramsToRel 2 ["a", "b", "a", "b", "c"]
      val ngramOrd = Rel.orderBy [RelExpr.Order.desc NlpRel.colCount, RelExpr.Order.asc NlpRel.colNgram] ngramRel

      val preds = LangDetect.detectTopK LangDetect.defaultDetector 3
        "The quick brown fox jumps over the lazy dog in the park."
      val langRel = NlpRel.langDetectToRel preds

      val dict = Hunspell.loadStrings {
        limits = NlpLimits.strict,
        aff = "SET UTF-8\nTRY esia\nSFX S Y 1\nSFX S 0 s .\n",
        dic = "2\ntest/S\ncat/S\n"
      }
      val hunRel = NlpRel.hunspellToRel dict {maxSuggestions = 3} ["cats", "tset", "unknownxyz"]
      val hunValids = Rel.getCol NlpRel.colValid hunRel
      val hunLemmas = Rel.getColOpt NlpRel.colLemma hunRel
      val hunSugs = Rel.getCol NlpRel.colSuggestions hunRel

      val tr = SpeechTranscript.fromSegments {
        language = SOME "en",
        segments = [
          {id = 0, startSec = 0.0, endSec = 1.25, text = "Hello world",
           speaker = SOME "Alice", confidence = SOME 0.94, words = []},
          {id = 1, startSec = 1.5, endSec = 3.0, text = "Good morning",
           speaker = SOME "Bob", confidence = NONE, words = []}
        ]
      }
      val trRel = NlpRel.transcriptToRel tr
      val trBack = NlpRel.relToTranscript trRel
    in
      check ("entitiesToRel rows and columns",
        Rel.nrows entRel = 3
        andalso Rel.getCol NlpRel.colText entRel = Vector.fromList ["Alice", "Bob", "Paris"]
        andalso Rel.getCol NlpRel.colLabel entRel = Vector.fromList ["PER", "PER", "LOC"]);
      check ("tfidfToRel rows match non-zero CSR entries",
        Rel.nrows tfidfRel = 6
        andalso Rel.hasCol (tfidfRel, "doc_id")
        andalso Rel.hasCol (tfidfRel, "term")
        andalso Rel.hasCol (tfidfRel, "count")
        andalso Rel.hasCol (tfidfRel, "tfidf"));
      check ("ngramsToRel counts distinct bigrams accurately",
        Rel.nrows ngramRel = 3
        andalso Vector.sub (Rel.orderedGetCol NlpRel.colNgram ngramOrd, 0) = "a b"
        andalso Vector.sub (Rel.orderedGetCol NlpRel.colCount ngramOrd, 0) = 2);
      check ("langDetectToRel emits top-K predictions",
        Rel.nrows langRel = List.length preds
        andalso Rel.nrows langRel >= 1
        andalso Vector.sub (Rel.getCol NlpRel.colLang langRel, 0) = "en");
      check ("hunspellToRel checks validity, stems, and suggestions",
        Rel.nrows hunRel = 3
        andalso Vector.sub (hunValids, 0) = true
        andalso Vector.sub (hunValids, 1) = false
        andalso Vector.sub (hunLemmas, 0) = SOME "cat"
        andalso String.isSubstring "test" (Vector.sub (hunSugs, 1)));
      check ("transcriptToRel -> relToTranscript lossless round-trip",
        Rel.nrows trRel = 2
        andalso SpeechTranscript.language trBack = SOME "en"
        andalso SpeechTranscript.fullText trBack = "Hello world Good morning"
        andalso List.length (SpeechTranscript.segments trBack) = 2
        andalso #speaker (hd (SpeechTranscript.segments trBack)) = SOME "Alice"
        andalso approx (#endSec (List.nth (SpeechTranscript.segments trBack, 1)), 3.0))
    end

  (* ---- 4. Relational Joins, Grouping & Error Handling ---- *)
  fun testRelationalWorkflowsAndErrors () =
    let
      val conlluStr =
        "1\tThe\tthe\tDET\t_\t_\t2\tdet\t_\t_\n"
        ^ "2\tdog\tdog\tNOUN\t_\t_\t3\tnsubj\t_\t_\n"
        ^ "3\tbarked\tbark\tVERB\t_\t_\t0\troot\t_\t_\n\n"
        ^ "1\tA\ta\tDET\t_\t_\t2\tdet\t_\t_\n"
        ^ "2\tcat\tcat\tNOUN\t_\t_\t3\tnsubj\t_\t_\n"
        ^ "3\tslept\tsleep\tVERB\t_\t_\t0\troot\t_\t_\n\n"
      val tokRel = NlpRel.conlluToRel (NlpCorpus.parseConlluString NlpLimits.defaults conlluStr)

      (* Join token table with UPOS category weights *)
      val uposMeta = Rel.fromColumns [
        RelCol.fromList NlpRel.colUpos ["DET", "NOUN", "VERB"],
        RelCol.fromList NlpRel.colValid [false, true, true]
      ]
      val joined = Rel.equijoin [RelCol.any NlpRel.colUpos] (tokRel, uposMeta)
      val contentOnly = Rel.select (RelExpr.eq (RelExpr.col NlpRel.colValid, RelExpr.litBool true)) joined

      val cTokCount = RelCol.int "tok_count"
      val byUpos = Rel.groupBy [RelCol.any NlpRel.colUpos] [RelExpr.Agg.count cTokCount] contentOnly
      val byUposOrd = Rel.orderBy [RelExpr.Order.asc NlpRel.colUpos] byUpos

      (* Join transcript with speaker metadata *)
      val tr = SpeechTranscript.fromSegments {
        language = SOME "en",
        segments = [
          {id = 0, startSec = 0.0, endSec = 2.0, text = "First", speaker = SOME "S1", confidence = SOME 0.9, words = []},
          {id = 1, startSec = 2.0, endSec = 5.0, text = "Second", speaker = SOME "S2", confidence = SOME 0.8, words = []},
          {id = 2, startSec = 5.0, endSec = 6.5, text = "Third", speaker = SOME "S1", confidence = SOME 0.95, words = []}
        ]
      }
      val trRel = NlpRel.transcriptToRel tr
      val cDur = RelCol.real "dur"
      val withDur = Rel.extend (cDur, RelExpr.sub (RelExpr.col NlpRel.colEndSec, RelExpr.col NlpRel.colStartSec)) trRel
      val cTotalDur = RelCol.real "total_dur"
      val bySpeaker = Rel.groupBy [RelCol.any NlpRel.colSpeaker] [RelExpr.Agg.sum (cTotalDur, cDur)] withDur
      val bySpeakerOrd = Rel.orderBy [RelExpr.Order.asc NlpRel.colSpeaker] bySpeaker

      (* Error cases *)
      val missingFormRel = Rel.fromColumns [RelCol.fromList NlpRel.colSentId [0]]
      val badSpanRel = Rel.fromColumns [
        RelCol.fromList NlpRel.colForm ["oops"],
        RelCol.fromList NlpRel.colStartByte [5],
        RelCol.fromList NlpRel.colEndByte [2]
      ]
      val badConlluRel = Rel.fromColumns [
        RelCol.fromList NlpRel.colForm ["x"],
        RelCol.fromList (RelCol.string "conllu_id") ["bad-id-foo"]
      ]
      val missingTextRel = Rel.fromColumns [
        RelCol.fromList NlpRel.colStartSec [0.0],
        RelCol.fromList NlpRel.colEndSec [1.0]
      ]
      val invertedSecRel = Rel.fromColumns [
        RelCol.fromList NlpRel.colStartSec [3.0],
        RelCol.fromList NlpRel.colEndSec [1.0],
        RelCol.fromList NlpRel.colText ["hi"]
      ]
      val (mSmall, matSmall) = NlpStats.fitTransformTfidf NlpStats.defaultTfidfOptions [["a", "b"]]
      val (mOther, _) = NlpStats.fitTransformTfidf NlpStats.defaultTfidfOptions [["x"]]
    in
      check ("Rel.equijoin + Rel.select + Rel.groupBy over conlluToRel",
        Rel.nrows joined = 6
        andalso Rel.nrows contentOnly = 4
        andalso Rel.orderedGetCol NlpRel.colUpos byUposOrd = Vector.fromList ["NOUN", "VERB"]
        andalso Rel.orderedGetCol cTokCount byUposOrd = Vector.fromList [2, 2]);
      check ("Rel.extend + Rel.groupBy over transcriptToRel computes per-speaker duration",
        Rel.orderedGetCol NlpRel.colSpeaker bySpeakerOrd = Vector.fromList ["S1", "S2"]
        andalso approx (Vector.sub (Rel.orderedGetCol cTotalDur bySpeakerOrd, 0), 3.5)
        andalso approx (Vector.sub (Rel.orderedGetCol cTotalDur bySpeakerOrd, 1), 3.0));
      ignore mSmall;
      raises ("relToDoc rejects missing form column", isNlpFormat, fn () => NlpRel.relToDoc missingFormRel);
      raises ("relToDoc rejects inverted byte spans", isNlpFormat, fn () => NlpRel.relToDoc badSpanRel);
      raises ("relToConllu rejects malformed conllu_id", isNlpFormat, fn () => NlpRel.relToConllu badConlluRel);
      raises ("tfidfToRel rejects vocab/matrix column mismatch", isNlpFormat, fn () => NlpRel.tfidfToRel (mOther, matSmall));
      raises ("ngramsToRel rejects n < 1", isNlpFormat, fn () => NlpRel.ngramsToRel 0 ["a"]);
      raises ("hunspellToRel rejects negative maxSuggestions", isNlpFormat, fn () =>
        NlpRel.hunspellToRel (Hunspell.loadStrings {limits = NlpLimits.strict, aff = "", dic = "0\n"}) {maxSuggestions = ~1} []);
      raises ("relToTranscript rejects missing text column", isNlpFormat, fn () => NlpRel.relToTranscript missingTextRel);
      raises ("relToTranscript rejects inverted timestamps", isNlpFormat, fn () => NlpRel.relToTranscript invertedSecRel)
    end

  fun testHardeningRegressions () =
    let
      (* Empty 0-row relations with missing required columns or wrong types must still fail *)
      val emptyMissingForm = Rel.empty [RelCol.any NlpRel.colSentId]
      val emptyWrongFormType = Rel.empty [RelCol.any (RelCol.int "form")]
      val emptyMissingText = Rel.empty [RelCol.any NlpRel.colStartSec, RelCol.any NlpRel.colEndSec]
      val emptyValidDoc = NlpRel.tokensToRel (NlpDoc.empty "")
      val emptyValidConllu = NlpRel.conlluToRel []
      val emptyValidTr = NlpRel.transcriptToRel SpeechTranscript.empty

      (* Partial byte span columns, negative token_id, huge gap bomb, malformed FEATS/DEPS *)
      val partialSpanRel = Rel.fromColumns [
        RelCol.fromList NlpRel.colForm ["hi"],
        RelCol.fromList NlpRel.colStartByte [0]
      ]
      val badTokIdRel = Rel.fromColumns [
        RelCol.fromList NlpRel.colForm ["hi"],
        RelCol.fromList NlpRel.colTokenId [0]
      ]
      val gapBombRel = Rel.fromColumns [
        RelCol.fromList NlpRel.colForm ["hi"],
        RelCol.fromList NlpRel.colStartByte [1000000000],
        RelCol.fromList NlpRel.colEndByte [1000000002]
      ]
      val badFeatsRel = Rel.fromColumns [
        RelCol.fromList NlpRel.colForm ["cat"],
        RelCol.fromList NlpRel.colFeats ["=Sing"]
      ]
      val badDepsRel = Rel.fromColumns [
        RelCol.fromList NlpRel.colForm ["cat"],
        RelCol.fromList (RelCol.string "deps") ["0:"]
      ]

      (* Multi-sentence doc: O(N) relToDoc + O(log S) entitiesToRel *)
      val nSents = 50
      val toksPerSent = 10
      val totalToks = nSents * toksPerSent
      val bigRel = Rel.fromColumns [
        RelCol.tabulate NlpRel.colSentId totalToks (fn i => i div toksPerSent),
        RelCol.tabulate NlpRel.colTokenId totalToks (fn i => (i mod toksPerSent) + 1),
        RelCol.tabulate NlpRel.colForm totalToks (fn _ => "w")
      ]
      val bigDoc0 = NlpRel.relToDoc bigRel
      val bigToks = NlpDoc.tokens bigDoc0
      val bigEnts = Vector.tabulate (nSents, fn s =>
        let
          val tokIdx = s * toksPerSent + 2
          val sp = #span (Vector.sub (bigToks, tokIdx))
        in
          {label = "ENT", startToken = tokIdx, endToken = tokIdx + 1, span = sp, score = 1.0}
        end)
      val bigDoc = NlpDoc.withEntities bigEnts bigDoc0
      val bigEntRel = NlpRel.entitiesToRel bigDoc
      val entSentIds = Rel.getCol NlpRel.colSentId bigEntRel
    in
      check ("valid empty relations round-trip cleanly",
        Vector.length (NlpDoc.tokens (NlpRel.relToDoc emptyValidDoc)) = 0
        andalso List.null (NlpRel.relToConllu emptyValidConllu)
        andalso List.null (SpeechTranscript.segments (NlpRel.relToTranscript emptyValidTr)));
      raises ("relToDoc rejects 0-row relation missing form", isNlpFormat, fn () => NlpRel.relToDoc emptyMissingForm);
      raises ("relToDoc rejects 0-row relation with wrong form type", isNlpFormat, fn () => NlpRel.relToDoc emptyWrongFormType);
      raises ("relToConllu rejects 0-row relation missing form", isNlpFormat, fn () => NlpRel.relToConllu emptyMissingForm);
      raises ("relToTranscript rejects 0-row relation missing text", isNlpFormat, fn () => NlpRel.relToTranscript emptyMissingText);
      raises ("relToDoc rejects start_byte without end_byte", isNlpFormat, fn () => NlpRel.relToDoc partialSpanRel);
      raises ("relToDoc rejects token_id < 1", isNlpFormat, fn () => NlpRel.relToDoc badTokIdRel);
      raises ("relToDoc rejects gigabyte byte-span padding bomb", isNlpLimit, fn () => NlpRel.relToDoc gapBombRel);
      raises ("relToDoc rejects empty key in FEATS", isNlpFormat, fn () => NlpRel.relToDoc badFeatsRel);
      raises ("relToConllu rejects empty deprel in DEPS", isNlpFormat, fn () => NlpRel.relToConllu badDepsRel);
      check ("multi-sentence relToDoc and entitiesToRel binary search align sent_id accurately",
        Vector.length (NlpDoc.sentences bigDoc) = nSents
        andalso Vector.length entSentIds = nSents
        andalso Vector.sub (entSentIds, 0) = 0
        andalso Vector.sub (entSentIds, 25) = 25
        andalso Vector.sub (entSentIds, nSents - 1) = nSents - 1)
    end

  val tests =
    Test.describe "nlp/relation"
      [Test.it "column-witnesses" testColumnWitnesses,
       Test.it "doc-and-conllu-roundtrips" testDocAndConlluRoundTrips,
       Test.it "all-remaining-bridges" testAllRemainingBridges,
       Test.it "relational-workflows-and-errors" testRelationalWorkflowsAndErrors,
       Test.it "hardening-regressions" testHardeningRegressions]
end

structure NlpRelMain = Main (struct val name = "nlp/relation" val tests = NlpRelTests.tests end)
val () = NlpRelMain.main ()
