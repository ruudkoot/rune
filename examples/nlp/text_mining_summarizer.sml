(* Standalone Rune-only example: Information Retrieval & Text Mining.
   Covers NlpStats (TF-IDF, BM25, PMI/NPMI/LogLikelihood collocations),
   NlpTrie (Aho-Corasick gazetteers, DaTrie, SA-IS SuffixArray), and
   NlpText (RAKE, TextRank, LexRank summarization, Naive Bayes, VADER). *)
structure TextMiningSummarizerExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("text_mining_summarizer failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun tokenizeWords (s : string) : string list =
    let
      val toks = NlpSegment.wordBreakWords s
    in
      List.tabulate (Vector.length toks, fn i =>
        String.map Char.toLower (#form (Vector.sub (toks, i))))
    end

  fun runStatsAndRetrieval () : unit =
    let
      val docsRaw = [
        "Machine learning algorithms process natural language text with statistical models.",
        "Information retrieval indexes documents using inverted BM25 and TF-IDF weighting.",
        "Natural language processing extracts keywords and summarizes long documents.",
        "Statistical collocations measure bigram association with pointwise mutual information."
      ]
      val docsTok = List.map tokenizeWords docsRaw

      val (tfidfModel, tfidfMat) = NlpStats.fitTransformTfidf NlpStats.defaultTfidfOptions docsTok
      val bm25 = NlpStats.buildBm25 NlpStats.defaultBm25Options docsTok
      val topBm25 = NlpStats.topKBm25 bm25 2 ["bm25", "documents"]
      val () = need (not (List.null topBm25) andalso #1 (List.hd topBm25) = 1,
                     "BM25 should rank retrieval document #1 first")

      val pmi = NlpStats.collocationScore NlpStats.Pmi {c12 = 12, c1 = 15, c2 = 16, n = 200}
      val npmi = NlpStats.collocationScore NlpStats.Npmi {c12 = 12, c1 = 15, c2 = 16, n = 200}
      val llr = NlpStats.collocationScore NlpStats.LogLikelihood {c12 = 12, c1 = 15, c2 = 16, n = 200}
      val colls = NlpStats.extractCollocations NlpStats.Pmi {minFreq = 2, topK = 3} docsTok
      val () = need (pmi > 2.0 andalso npmi > 0.5 andalso llr > 10.0, "Collocation score sanity check failed")
      val () = need (not (List.null colls), "Expected repeated bigram 'natural language' in collocations")
    in
      print ("  Stats & IR: vocab=" ^ Int.toString (NlpStats.vocabSize (NlpStats.tfidfVocab tfidfModel))
             ^ ", tfidfRows=" ^ Int.toString (#numRows tfidfMat)
             ^ ", topBM25=doc" ^ Int.toString (#1 (List.hd topBm25))
             ^ " (" ^ fmt2 (#2 (List.hd topBm25)) ^ ")"
             ^ ", PMI=" ^ fmt2 pmi ^ "\n")
    end

  fun runTriesAndGazetteer () : unit =
    let
      val patterns = [
        ("natural language", 10),
        ("natural language processing", 11),
        ("Standard ML", 12),
        ("BM25", 13)
      ]
      val ac = NlpTrie.AhoCorasick.buildWithIds patterns
      val text = "Standard ML supports natural language processing and BM25 retrieval."
      val allMatches = NlpTrie.AhoCorasick.searchAll (ac, text)
      val lmlMatches = NlpTrie.AhoCorasick.searchLeftmostLongest (ac, text)
      val () = need (List.length allMatches = 4, "AhoCorasick searchAll expected 4 matches")
      val () = need (List.length lmlMatches = 3, "AhoCorasick leftmost-longest expected 3 matches")

      val da = NlpTrie.DaTrie.build [("alpha", 1), ("algorithm", 2), ("algo", 3)]
      val prefs = NlpTrie.DaTrie.commonPrefixSearch (da, "algorithms", 0)
      val () = need (prefs = [(4, 3), (9, 2)], "DaTrie commonPrefixSearch mismatch")

      val rep = NlpTrie.SuffixArray.frequentUtf8Substrings
        ("nlp-pipeline nlp-stats nlp-trie", {minLen = 4, maxLen = 6, minFreq = 3, maxResults = 5})
      val () = need (not (List.null rep), "SuffixArray should find repeated 'nlp-' prefix")
    in
      print ("  Tries: AhoCorasick all=" ^ Int.toString (List.length allMatches)
             ^ "/lml=" ^ Int.toString (List.length lmlMatches)
             ^ ", DaTrie prefixes=" ^ Int.toString (List.length prefs)
             ^ ", SA-IS repeated=" ^ #1 (List.hd rep) ^ "\n")
    end

  fun runSummarizerAndSentiment () : unit =
    let
      val article =
        "Natural language processing turns raw text into structured linguistic data. " ^
        "Statistical keyword extractors like RAKE and TextRank score salient phrases automatically. " ^
        "Extractive summarizers such as TextRank and LexRank select central sentences from the document graph. " ^
        "LexRank compares sentence TF-IDF vectors using cosine similarity before running PageRank. " ^
        "The weather outside is warm and sunny today."

      val rakeKws = NlpText.rake NlpText.defaultRakeOptions article
      val trKws = NlpText.textRankKeywords NlpText.defaultTextRankKeywordOptions article
      val trSum = NlpText.textRankSummarize {
        language = "en", damping = 0.85, maxIter = 100, tol = 1e~6, topK = 2
      } article
      val lrSum = NlpText.lexRankSummarize {
        language = "en", damping = 0.85, maxIter = 100, tol = 1e~6, topK = 2
      } article
      val () = need (not (List.null rakeKws) andalso not (List.null trKws), "Keyword extractors returned empty")
      val () = need (List.length trSum = 2 andalso List.length lrSum = 2, "Summarizers expected 2 sentences")

      val posVader = NlpText.sentimentVader "This pure SML NLP library is genuinely awesome and fast!!"
      val negVader = NlpText.sentimentVader "The broken parser is terribly slow and awful."
      val () = need (#compound posVader > 0.5 andalso #compound negVader < ~0.5,
                     "VADER polarity check failed")

      val nb = NlpText.trainNaiveBayes NlpText.defaultNbOptions [
        (["fast", "clean", "awesome", "great"], "pos"),
        (["broken", "slow", "awful", "buggy"], "neg")
      ]
      val nbPred = NlpText.predictNaiveBayes nb ["clean", "fast"]
      val () = need (#label nbPred = "pos", "NaiveBayes prediction mismatch")
    in
      print ("  Summarizer & Sentiment: RAKE top=\"" ^ #phrase (List.hd rakeKws)
             ^ "\", LexRank s0=" ^ Int.toString (#index (List.hd lrSum))
             ^ ", VADER(pos/neg)=(" ^ fmt2 (#compound posVader) ^ "/" ^ fmt2 (#compound negVader) ^ ")\n")
    end

  fun main () : unit =
    let
      val () = print "nlp/text_mining_summarizer:\n"
      val () = runStatsAndRetrieval ()
      val () = runTriesAndGazetteer ()
      val () = runSummarizerAndSentiment ()
    in
      print "PASS nlp/text_mining_summarizer\n"
    end
end

val () = TextMiningSummarizerExample.main ()
