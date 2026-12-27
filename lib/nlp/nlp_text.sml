(* Keyword extraction (RAKE, TextRank), extractive summarization (TextRank, LexRank),
   Naive Bayes and TF-IDF Logistic Regression classifiers, and VADER sentiment analysis
   (docs/plans/lib/nlp.md, M12).

   Implements: NLP_TEXT *)
structure NlpText :> NLP_TEXT =
struct
  type keyword = {
    phrase : string,
    score : real
  }

  type ranked_sentence = {
    index : int,
    text : string,
    score : real
  }

  type rake_options = {
    language : string,
    minWords : int,
    maxWords : int,
    topK : int
  }

  type textrank_keyword_options = {
    language : string,
    window : int,
    damping : real,
    maxIter : int,
    tol : real,
    topK : int
  }

  type summarize_options = {
    language : string,
    damping : real,
    maxIter : int,
    tol : real,
    topK : int
  }

  datatype nb_variant =
      Multinomial
    | Complement

  type nb_options = {
    variant : nb_variant,
    alpha : real,
    fitPrior : bool
  }

  type nb_classifier = {
    variant : nb_variant,
    labels : string vector,
    logPriors : real vector,
    wordWeights : real vector StringMap.map
  }

  type logistic_options = {
    l2 : real,
    maxIter : int,
    tol : real,
    minDf : int
  }

  type logistic_classifier = {
    tfidf : NlpStats.tfidf_model,
    labels : string vector,
    numFeatures : int,
    weights : real vector
  }

  type class_prediction = {
    label : string,
    score : real,
    probs : (string * real) list
  }

  type vader_score = {
    neg : real,
    neu : real,
    pos : real,
    compound : real
  }

  (* ---- Shared lazy once & text utilities ---- *)

  fun once (build : unit -> 'a) : unit -> 'a =
    let val cell = ref NONE
    in
      fn () =>
        case !cell of
          SOME v => v
        | NONE => let val v = build () in cell := SOME v; v end
    end

  fun checkInputLen (s : string) : unit =
    NlpLimits.checkCap ("inputBytes", #maxInputBytes NlpLimits.defaults, String.size s)

  fun isWordContent (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then false
        else
          let
            val (cp, w) = Utf8.next (s, i)
            val maj = CodePoint.major (CodePoint.category cp)
          in
            if maj = CodePoint.Letter orelse maj = CodePoint.Number then true
            else loop (i + w)
          end
    in
      loop 0
    end

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun isWs i =
        let val c = String.sub (s, i)
        in c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" end
      fun findLo i = if i < n andalso isWs i then findLo (i + 1) else i
      fun findHi j = if j > 0 andalso isWs (j - 1) then findHi (j - 1) else j
      val lo = findLo 0
      val hi = findHi n
    in
      if hi <= lo then "" else String.substring (s, lo, hi - lo)
    end

  fun takeK (k : int, xs : 'a list) : 'a list =
    if k <= 0 then []
    else
      case xs of
        [] => []
      | x :: rest => x :: takeK (k - 1, rest)

  fun cmpRealDescStrAsc ((s1 : string, v1 : real), (s2 : string, v2 : real)) : order =
    if v1 > v2 then LESS
    else if v1 < v2 then GREATER
    else String.compare (s1, s2)

  (* ---- Self-contained sparse PageRank power iteration (O(V + E) per iter) ---- *)

  fun pageRankSparse
        (n : int, adj : (int * real) list vector, damping : real, maxIter : int, tol : real)
        : real array =
    if n <= 0 then Array.array (0, 0.0)
    else
      let
        val nReal = Real.fromInt n
        val rank = Array.array (n, 1.0 / nReal)
        val nextRank = Array.array (n, 0.0)
        val rowSums =
          Vector.tabulate (n, fn i =>
            List.foldl (fn ((j, w), acc) => if i = j then acc else acc + w) 0.0 (Vector.sub (adj, i)))

        fun step iter =
          if iter >= maxIter then ()
          else
            let
              fun calcDangling (i, acc) =
                if i >= n then acc
                else if Vector.sub (rowSums, i) <= 0.0 then calcDangling (i + 1, acc + Array.sub (rank, i))
                else calcDangling (i + 1, acc)
              val dangling = calcDangling (0, 0.0)
              val baseVal = (1.0 - damping + damping * dangling) / nReal

              fun initNext j =
                if j >= n then ()
                else (Array.update (nextRank, j, baseVal); initNext (j + 1))
              val () = initNext 0

              fun pushFrom i =
                if i >= n then ()
                else
                  let val rs = Vector.sub (rowSums, i)
                  in
                    if rs > 0.0 then
                      let val share = damping * Array.sub (rank, i) / rs
                      in
                        List.app (fn (j, w) =>
                          if i <> j then
                            Array.update (nextRank, j, Array.sub (nextRank, j) + share * w)
                          else ()) (Vector.sub (adj, i))
                      end
                    else ();
                    pushFrom (i + 1)
                  end
              val () = pushFrom 0

              fun calcDiff (i, acc) =
                if i >= n then acc
                else calcDiff (i + 1, acc + Real.abs (Array.sub (nextRank, i) - Array.sub (rank, i)))
              val diff = calcDiff (0, 0.0)
            in
              Array.copy {src = nextRank, dst = rank, di = 0};
              if diff <= tol then () else step (iter + 1)
            end
      in
        step 0;
        rank
      end

  (* ---- RAKE keyword extraction ---- *)

  val defaultRakeOptions : rake_options = {
    language = "en",
    minWords = 1,
    maxWords = 4,
    topK = 10
  }

  fun rake (opts : rake_options) (text : string) : keyword list =
    let
      val () = checkInputLen text
      val minW = #minWords opts
      val maxW = #maxWords opts
      val topK = #topK opts
      val lang = #language opts
      val _ =
        if minW < 1 then NlpError.fail (NlpError.Format, "RAKE minWords must be >= 1")
        else if maxW < minW then NlpError.fail (NlpError.Format, "RAKE maxWords must be >= minWords")
        else if topK < 0 then NlpError.fail (NlpError.Format, "RAKE topK must be >= 0")
        else ()
    in
      if topK = 0 then []
      else
        let
          val sentSpans = NlpSegment.sentenceBreakSpans text
      val phrasesRev = ref ([] : (string * string list) list)

      fun flushPhrase (origRev, normRev) =
        let
          val orig = List.rev origRev
          val norm = List.rev normRev
          val len = List.length norm
        in
          if len >= minW andalso len <= maxW then
            phrasesRev := (String.concatWith " " orig, norm) :: !phrasesRev
          else ()
        end

      val () =
        Vector.app (fn sp =>
          let
            val sStr = NlpSpan.slice (text, sp)
            val toks = NlpSegment.wordBreakTokens sStr
            val nToks = Vector.length toks
            fun scan (i, origRev, normRev) =
              if i >= nToks then flushPhrase (origRev, normRev)
              else
                let
                  val f = #form (Vector.sub (toks, i))
                  val lf = CaseFold.toLowerString f
                  val isDelim =
                    not (isWordContent f) orelse NlpSegment.isStopword lang lf
                in
                  if isDelim then (
                    flushPhrase (origRev, normRev);
                    scan (i + 1, [], [])
                  ) else
                    scan (i + 1, f :: origRev, lf :: normRev)
                end
          in
            scan (0, [], [])
          end) sentSpans

      val phrases = List.rev (!phrasesRev)
      val freqMap = ref StringMap.empty
      val degMap = ref StringMap.empty
      val () =
        List.app (fn (_, words) =>
          let val len = List.length words
          in
            List.app (fn w => (
              freqMap := StringMap.insertWith (op +) (!freqMap, w, 1);
              degMap := StringMap.insertWith (op +) (!degMap, w, len)
            )) words
          end) phrases

      val wordScoreMap =
        StringMap.foldli (fn (w, freq, m) =>
          let val deg = case StringMap.find (!degMap, w) of SOME d => d | NONE => freq
          in StringMap.insert (m, w, Real.fromInt deg / Real.fromInt freq) end)
          StringMap.empty (!freqMap)

      val dedupMap =
        List.foldl (fn ((origPhrase, words), m) =>
          let
            val normKey = String.concatWith " " words
            val sc =
              List.foldl (fn (w, acc) =>
                acc + (case StringMap.find (wordScoreMap, w) of SOME v => v | NONE => 0.0))
                0.0 words
          in
            case StringMap.find (m, normKey) of
              NONE => StringMap.insert (m, normKey, (origPhrase, sc))
            | SOME (_, prevSc) =>
                if sc > prevSc then StringMap.insert (m, normKey, (origPhrase, sc)) else m
          end) StringMap.empty phrases

      val ranked =
        ListSort.sort (fn (a, b) => cmpRealDescStrAsc ((#phrase a, #score a), (#phrase b, #score b)))
          (StringMap.foldl (fn ((p, sc), acc) => {phrase = p, score = sc} :: acc) [] dedupMap)
        in
          takeK (topK, ranked)
        end
    end

  (* ---- TextRank Keywords ---- *)

  val defaultTextRankKeywordOptions : textrank_keyword_options = {
    language = "en",
    window = 4,
    damping = 0.85,
    maxIter = 100,
    tol = 1e~6,
    topK = 10
  }

  fun validateGraphParams (damping : real, maxIter : int, tol : real, topK : int) : unit =
    if not (Real.isFinite damping) orelse damping <= 0.0 orelse damping >= 1.0 then
      NlpError.fail (NlpError.Format, "PageRank damping must be in (0.0, 1.0)")
    else if maxIter < 1 then
      NlpError.fail (NlpError.Format, "PageRank maxIter must be >= 1")
    else if not (Real.isFinite tol) orelse tol < 0.0 then
      NlpError.fail (NlpError.Format, "PageRank tol must be >= 0.0")
    else if topK < 0 then
      NlpError.fail (NlpError.Format, "topK must be >= 0")
    else ()

  fun textRankKeywords (opts : textrank_keyword_options) (text : string) : keyword list =
    let
      val () = checkInputLen text
      val () = validateGraphParams (#damping opts, #maxIter opts, #tol opts, #topK opts)
      val window = #window opts
      val _ =
        if window < 2 then NlpError.fail (NlpError.Format, "TextRank window must be >= 2")
        else ()
      val lang = #language opts
      val toks = NlpSegment.wordBreakTokens text
      val tokInfo =
        Vector.map (fn (t : NlpDoc.token) =>
          let
            val f = #form t
            val lf = CaseFold.toLowerString f
            val keep = isWordContent f andalso not (NlpSegment.isStopword lang lf)
          in
            (f, lf, keep)
          end) toks
      val keptTerms =
        Vector.foldr (fn ((_, lf, keep), acc) => if keep then lf :: acc else acc) [] tokInfo
      val uniqueTerms = Vector.fromList (StringSet.toList (
        List.foldl (fn (w, s) => StringSet.add (s, w)) StringSet.empty keptTerms))
      val numNodes = Vector.length uniqueTerms
    in
      if numNodes = 0 orelse #topK opts = 0 then []
      else
        let
          val termToId =
            Vector.foldli (fn (i, w, m) => StringMap.insert (m, w, i)) StringMap.empty uniqueTerms
          val adjMaps : real IntMap.map array = Array.array (numNodes, IntMap.empty)
          fun addUndir (u, v) =
            (Array.update (adjMaps, u, IntMap.insertWith (op +) (Array.sub (adjMaps, u), v, 1.0));
             Array.update (adjMaps, v, IntMap.insertWith (op +) (Array.sub (adjMaps, v), u, 1.0)))
          val nAll = Vector.length tokInfo
          fun addEdges i =
            if i >= nAll then ()
            else
              let val (_, lfi, ki) = Vector.sub (tokInfo, i)
              in
                if not ki then addEdges (i + 1)
                else
                  let
                    val idI = StringMap.lookup (termToId, lfi)
                    val stop = Int.min (nAll, i + window)
                    fun inner j =
                      if j >= stop then ()
                      else
                        let val (_, lfj, kj) = Vector.sub (tokInfo, j)
                        in
                          if kj then
                            let val idJ = StringMap.lookup (termToId, lfj)
                            in
                              if idI <> idJ then addUndir (idI, idJ) else ()
                            end
                          else ();
                          inner (j + 1)
                        end
                  in
                    inner (i + 1);
                    addEdges (i + 1)
                  end
              end
          val () = addEdges 0
          val adjVec = Vector.tabulate (numNodes, fn i => IntMap.toList (Array.sub (adjMaps, i)))
          val scores = pageRankSparse (numNodes, adjVec, #damping opts, #maxIter opts, #tol opts)
          val termScoreMap =
            Vector.foldli (fn (i, w, m) => StringMap.insert (m, w, Array.sub (scores, i)))
              StringMap.empty uniqueTerms

          (* Select top 1/3 candidate keywords (at least topK) and collapse adjacent runs *)
          val numKeep = Int.min (numNodes, Int.max (#topK opts, (numNodes + 2) div 3))
          val sortedNodes =
            ListSort.sort (fn (a, b) => cmpRealDescStrAsc (a, b))
              (List.tabulate (numNodes, fn i => (Vector.sub (uniqueTerms, i), Array.sub (scores, i))))
          val topSet =
            List.foldl (fn ((w, _), s) => StringSet.add (s, w))
              StringSet.empty (takeK (numKeep, sortedNodes))

          val phraseMap = ref StringMap.empty
          fun recordPhrase (origRev, normRev, scSum) =
            case normRev of
              [] => ()
            | _ =>
                let
                  val orig = String.concatWith " " (List.rev origRev)
                  val key = String.concatWith " " (List.rev normRev)
                in
                  case StringMap.find (!phraseMap, key) of
                    NONE => phraseMap := StringMap.insert (!phraseMap, key, (orig, scSum))
                  | SOME (_, prev) =>
                      if scSum > prev then
                        phraseMap := StringMap.insert (!phraseMap, key, (orig, scSum))
                      else ()
                end

          fun collapse (i, origRev, normRev, scSum) =
            if i >= nAll then recordPhrase (origRev, normRev, scSum)
            else
              let val (f, lf, keep) = Vector.sub (tokInfo, i)
              in
                if keep andalso StringSet.member (topSet, lf) then
                  let val s = StringMap.lookup (termScoreMap, lf)
                  in collapse (i + 1, f :: origRev, lf :: normRev, scSum + s) end
                else (
                  recordPhrase (origRev, normRev, scSum);
                  collapse (i + 1, [], [], 0.0)
                )
              end
          val () = collapse (0, [], [], 0.0)

          val ranked =
            ListSort.sort (fn (a, b) => cmpRealDescStrAsc ((#phrase a, #score a), (#phrase b, #score b)))
              (StringMap.foldl (fn ((p, sc), acc) => {phrase = p, score = sc} :: acc) [] (!phraseMap))
        in
          takeK (#topK opts, ranked)
        end
    end

  (* ---- TextRank & LexRank Extractive Summarization ---- *)

  val defaultSummarizeOptions : summarize_options = {
    language = "en",
    damping = 0.85,
    maxIter = 100,
    tol = 1e~6,
    topK = 3
  }

  fun extractSentences (lang : string, text : string) : (int * string * string list) vector =
    let
      val spans = NlpSegment.sentenceBreakSpans text
      val n = Vector.length spans
      fun collect (i, outIdx, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let
            val raw = trim (NlpSpan.slice (text, Vector.sub (spans, i)))
          in
            if raw = "" then collect (i + 1, outIdx, acc)
            else
              let
                val toks = NlpSegment.wordBreakTokens raw
                val words =
                  Vector.foldr (fn (t : NlpDoc.token, wAcc) =>
                    let
                      val f = #form t
                      val lf = CaseFold.toLowerString f
                    in
                      if isWordContent f andalso not (NlpSegment.isStopword lang lf) then
                        lf :: wAcc
                      else
                        wAcc
                    end) [] toks
              in
                collect (i + 1, outIdx + 1, (outIdx, raw, words) :: acc)
              end
          end
    in
      collect (0, 0, [])
    end

  val maxSummarySents = 2048

  fun rankSummarySentences
        (opts : summarize_options, sents : (int * string * string list) vector, adj : (int * real) list vector)
      : ranked_sentence list =
    let
      val n = Vector.length sents
      val ranks = pageRankSparse (n, adj, #damping opts, #maxIter opts, #tol opts)
      val items =
        List.tabulate (n, fn i =>
          let val (idx, txt, _) = Vector.sub (sents, i)
          in {index = idx, text = txt, score = Array.sub (ranks, i)} : ranked_sentence end)
      val sorted =
        ListSort.sort (fn (a : ranked_sentence, b : ranked_sentence) =>
          if #score a > #score b then LESS
          else if #score a < #score b then GREATER
          else Int.compare (#index a, #index b)) items
    in
      takeK (#topK opts, sorted)
    end

  fun textRankSummarize (opts : summarize_options) (text : string) : ranked_sentence list =
    let
      val () = checkInputLen text
      val () = validateGraphParams (#damping opts, #maxIter opts, #tol opts, #topK opts)
      val sents = extractSentences (#language opts, text)
      val n = Vector.length sents
    in
      if n = 0 orelse #topK opts = 0 then []
      else
        let
          val () = NlpLimits.checkCap ("summarySentences", maxSummarySents, n)
          val sets =
            Vector.map (fn (_, _, ws) =>
              List.foldl (fn (w, s) => StringSet.add (s, w)) StringSet.empty ws) sents
          val adjArr : (int * real) list array = Array.array (n, [])
          fun fill i =
            if i >= n then ()
            else
              let
                val si = Vector.sub (sets, i)
                val li = StringSet.size si
                fun col j =
                  if j >= n then ()
                  else
                    let
                      val sj = Vector.sub (sets, j)
                      val lj = StringSet.size sj
                      val overlap =
                        StringSet.foldl (fn (w, c) =>
                          if StringSet.member (sj, w) then c + 1 else c) 0 si
                      val w =
                        if overlap = 0 then 0.0
                        else
                          let val denom = Math.ln (Real.fromInt li) + Math.ln (Real.fromInt lj)
                          in
                            if denom > 1e~12 then Real.fromInt overlap / denom
                            else Real.fromInt overlap / Real.fromInt (li + lj)
                          end
                    in
                      if w > 0.0 then (
                        Array.update (adjArr, i, (j, w) :: Array.sub (adjArr, i));
                        Array.update (adjArr, j, (i, w) :: Array.sub (adjArr, j))
                      ) else ();
                      col (j + 1)
                    end
              in
                col (i + 1);
                fill (i + 1)
              end
          val () = fill 0
        in
          rankSummarySentences (opts, sents, Array.vector adjArr)
        end
    end

  fun sparseDot (xs : (int * real) list, ys : (int * real) list) : real =
    case (xs, ys) of
      ([], _) => 0.0
    | (_, []) => 0.0
    | ((i1, v1) :: r1, (i2, v2) :: r2) =>
        if i1 = i2 then v1 * v2 + sparseDot (r1, r2)
        else if i1 < i2 then sparseDot (r1, ys)
        else sparseDot (xs, r2)

  fun lexRankSummarize (opts : summarize_options) (text : string) : ranked_sentence list =
    let
      val () = checkInputLen text
      val () = validateGraphParams (#damping opts, #maxIter opts, #tol opts, #topK opts)
      val sents = extractSentences (#language opts, text)
      val n = Vector.length sents
    in
      if n = 0 orelse #topK opts = 0 then []
      else
        let
          val () = NlpLimits.checkCap ("summarySentences", maxSummarySents, n)
          val docs = Vector.foldr (fn ((_, _, ws), acc) => ws :: acc) [] sents
          val tfidfOpts : NlpStats.tfidf_options = {
            vocab = NlpStats.defaultVocabOptions,
            sublinearTf = false,
            smoothIdf = true,
            norm = NlpStats.L2
          }
          val (_, mat) = NlpStats.fitTransformTfidf tfidfOpts docs
          val rows = Vector.tabulate (n, fn i => NlpStats.csrRow (mat, i))
          val adjArr : (int * real) list array = Array.array (n, [])
          fun fill i =
            if i >= n then ()
            else
              let
                val ri = Vector.sub (rows, i)
                fun col j =
                  if j >= n then ()
                  else
                    let val w = Real.max (0.0, sparseDot (ri, Vector.sub (rows, j)))
                    in
                      if w > 0.0 then (
                        Array.update (adjArr, i, (j, w) :: Array.sub (adjArr, i));
                        Array.update (adjArr, j, (i, w) :: Array.sub (adjArr, j))
                      ) else ();
                      col (j + 1)
                    end
              in
                col (i + 1);
                fill (i + 1)
              end
          val () = fill 0
        in
          rankSummarySentences (opts, sents, Array.vector adjArr)
        end
    end

  (* ---- Shared softmax prediction helper ---- *)

  fun softmaxScores (labels : string vector, logits : real array) : class_prediction =
    let
      val k = Vector.length labels
      fun findMax (i, m) =
        if i >= k then m
        else findMax (i + 1, Real.max (m, Array.sub (logits, i)))
      val maxZ = findMax (1, Array.sub (logits, 0))
      val exps = Array.tabulate (k, fn i => Math.exp (Array.sub (logits, i) - maxZ))
      val sumExp = Array.foldl (op +) 0.0 exps
      val probsList =
        List.tabulate (k, fn i => (Vector.sub (labels, i), Array.sub (exps, i) / sumExp))
      val sorted = ListSort.sort cmpRealDescStrAsc probsList
      val (bestLabel, bestProb) = hd sorted
    in
      {label = bestLabel, score = bestProb, probs = sorted}
    end

  (* ---- Multinomial & Complement Naive Bayes ---- *)

  val defaultNbOptions : nb_options = {
    variant = Multinomial,
    alpha = 1.0,
    fitPrior = true
  }

  fun trainNaiveBayes (opts : nb_options) (samples : (string list * string) list) : nb_classifier =
    let
      val alpha = #alpha opts
      val _ =
        if List.null samples then
          NlpError.fail (NlpError.Format, "trainNaiveBayes requires a non-empty training corpus")
        else if not (Real.isFinite alpha) orelse alpha <= 0.0 then
          NlpError.fail (NlpError.Format, "Naive Bayes smoothing alpha must be > 0.0")
        else ()

      val labelSet =
        List.foldl (fn ((_, lbl), s) => StringSet.add (s, lbl)) StringSet.empty samples
      val labels = Vector.fromList (StringSet.toList labelSet)
      val numClasses = Vector.length labels
      val labelIdx =
        Vector.foldli (fn (i, lbl, m) => StringMap.insert (m, lbl, i)) StringMap.empty labels

      val classDocCounts = Array.array (numClasses, 0)
      val classTokTotals = Array.array (numClasses, 0)
      val vocabCounts = ref StringMap.empty

      val () =
        List.app (fn (toks, lbl) =>
          let val ci = StringMap.lookup (labelIdx, lbl)
          in
            Array.update (classDocCounts, ci, Array.sub (classDocCounts, ci) + 1);
            List.app (fn tok =>
              let
                val arr =
                  case StringMap.find (!vocabCounts, tok) of
                    SOME a => a
                  | NONE =>
                      let
                        val nextV = StringMap.size (!vocabCounts) + 1
                        val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize NlpLimits.defaults, nextV)
                        val () =
                          if numClasses > 0 andalso nextV > 16777216 div numClasses then
                            NlpError.fail (NlpError.LimitExceeded, "Naive Bayes parameter table exceeds cap")
                          else ()
                        val a = Array.array (numClasses, 0)
                      in vocabCounts := StringMap.insert (!vocabCounts, tok, a); a end
              in
                Array.update (arr, ci, Array.sub (arr, ci) + 1);
                Array.update (classTokTotals, ci, Array.sub (classTokTotals, ci) + 1)
              end) toks
          end) samples

      val vocabSize = StringMap.size (!vocabCounts)
      val totalDocs = Real.fromInt (List.length samples)
      val logPriors =
        Vector.tabulate (numClasses, fn ci =>
          if #fitPrior opts then
            Math.ln (Real.fromInt (Array.sub (classDocCounts, ci)) / totalDocs)
          else
            ~(Math.ln (Real.fromInt numClasses)))

      val wordWeights =
        case #variant opts of
          Multinomial =>
            let
              val denoms =
                Vector.tabulate (numClasses, fn ci =>
                  Real.fromInt (Array.sub (classTokTotals, ci)) + alpha * Real.fromInt vocabSize)
            in
              StringMap.map (fn arr =>
                Vector.tabulate (numClasses, fn ci =>
                  Math.ln ((Real.fromInt (Array.sub (arr, ci)) + alpha) / Vector.sub (denoms, ci))))
                (!vocabCounts)
            end
        | Complement =>
            let
              val totalAllToks = Array.foldl (op +) 0 classTokTotals
              val compDenoms =
                Vector.tabulate (numClasses, fn ci =>
                  let val compTot = totalAllToks - Array.sub (classTokTotals, ci)
                  in Real.fromInt compTot + alpha * Real.fromInt vocabSize end)
              val rawWeights =
                StringMap.map (fn arr =>
                  let
                    val tokTotal = Array.foldl (op +) 0 arr
                  in
                    Vector.tabulate (numClasses, fn ci =>
                      let
                        val compCnt = tokTotal - Array.sub (arr, ci)
                        val w = Math.ln ((Real.fromInt compCnt + alpha) / Vector.sub (compDenoms, ci))
                      in
                        ~w
                      end)
                  end) (!vocabCounts)
              val l1Sums = Array.array (numClasses, 0.0)
              val () =
                StringMap.app (fn wv =>
                  let
                    fun addCi ci =
                      if ci >= numClasses then ()
                      else (
                        Array.update (l1Sums, ci,
                          Array.sub (l1Sums, ci) + Real.abs (Vector.sub (wv, ci)));
                        addCi (ci + 1)
                      )
                  in
                    addCi 0
                  end) rawWeights
            in
              StringMap.map (fn wv =>
                Vector.tabulate (numClasses, fn ci =>
                  let val s = Array.sub (l1Sums, ci)
                  in if s <= 1e~12 then Vector.sub (wv, ci) else Vector.sub (wv, ci) / s end))
                rawWeights
            end
    in
      {
        variant = #variant opts,
        labels = labels,
        logPriors = logPriors,
        wordWeights = wordWeights
      }
    end

  fun predictNaiveBayes (model : nb_classifier) (tokens : string list) : class_prediction =
    let
      val k = Vector.length (#labels model)
      val logits = Array.tabulate (k, fn ci => Vector.sub (#logPriors model, ci))
      val () =
        List.app (fn tok =>
          case StringMap.find (#wordWeights model, tok) of
            NONE => ()
          | SOME wv =>
              let
                fun addCi ci =
                  if ci >= k then ()
                  else (
                    Array.update (logits, ci, Array.sub (logits, ci) + Vector.sub (wv, ci));
                    addCi (ci + 1)
                  )
              in
                addCi 0
              end) tokens
    in
      softmaxScores (#labels model, logits)
    end

  (* ---- L2-Regularized TF-IDF Logistic Regression (L-BFGS) ---- *)

  val defaultLogisticOptions : logistic_options = {
    l2 = 0.1,
    maxIter = 100,
    tol = 1e~6,
    minDf = 1
  }

  fun dotArr (a : real array, b : real array) : real =
    let
      val n = Array.length a
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + Array.sub (a, i) * Array.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun axpyArr (alpha : real, x : real array, y : real array) : unit =
    let
      val n = Array.length x
      fun loop i =
        if i >= n then ()
        else (
          Array.update (y, i, Array.sub (y, i) + alpha * Array.sub (x, i));
          loop (i + 1)
        )
    in
      loop 0
    end

  fun trainLogistic (opts : logistic_options) (samples : (string list * string) list) : logistic_classifier =
    let
      val l2 = #l2 opts
      val maxIter = #maxIter opts
      val tol = #tol opts
      val minDf = #minDf opts
      val _ =
        if List.null samples then
          NlpError.fail (NlpError.Format, "trainLogistic requires a non-empty training corpus")
        else if not (Real.isFinite l2) orelse l2 < 0.0 then
          NlpError.fail (NlpError.Format, "Logistic l2 must be >= 0.0")
        else if maxIter < 1 then
          NlpError.fail (NlpError.Format, "Logistic maxIter must be >= 1")
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          NlpError.fail (NlpError.Format, "Logistic tol must be >= 0.0")
        else if minDf < 1 then
          NlpError.fail (NlpError.Format, "Logistic minDf must be >= 1")
        else ()

      val docs = List.map #1 samples
      val labelSet =
        List.foldl (fn ((_, lbl), s) => StringSet.add (s, lbl)) StringSet.empty samples
      val labels = Vector.fromList (StringSet.toList labelSet)
      val numClasses = Vector.length labels
      val labelIdx =
        Vector.foldli (fn (i, lbl, m) => StringMap.insert (m, lbl, i)) StringMap.empty labels
      val yVec = Vector.fromList (List.map (fn (_, lbl) => StringMap.lookup (labelIdx, lbl)) samples)

      val tfidfOpts : NlpStats.tfidf_options = {
        vocab = {minDf = minDf, maxDf = 1.0, maxFeatures = NONE},
        sublinearTf = true,
        smoothIdf = true,
        norm = NlpStats.L2
      }
      val (tfidfModel, xMat) = NlpStats.fitTransformTfidf tfidfOpts docs
      val numSamples = #rows xMat
      val numFeat = #cols xMat
      val stride = numFeat + 1
      val () =
        if numClasses > 0 andalso stride > 16777216 div numClasses then
          NlpError.fail (
            NlpError.LimitExceeded,
            "Logistic parameter table (" ^ Int.toString numClasses ^ "x" ^ Int.toString stride
            ^ ") exceeds cap 16777216"
          )
        else ()
      val dim = numClasses * stride
      val w = Array.array (dim, 0.0)
    in
      if numClasses <= 1 then
        {
          tfidf = tfidfModel,
          labels = labels,
          numFeatures = numFeat,
          weights = Array.vector w
        }
      else
        let
          val rowPtr = #rowPtr xMat
          val colIdx = #colIdx xMat
          val values = #values xMat
          val logits = Array.array (numClasses, 0.0)
          val probs = Array.array (numClasses, 0.0)

          fun evalLossGrad (params : real array, gradOut : real array) : real =
            let
              val () = Array.modify (fn _ => 0.0) gradOut
              fun sampleLoop (i, lossAcc) =
                if i >= numSamples then lossAcc
                else
                  let
                    val rowStart = Vector.sub (rowPtr, i)
                    val rowEnd = Vector.sub (rowPtr, i + 1)
                    val yi = Vector.sub (yVec, i)
                    fun calcLogit c =
                      if c >= numClasses then ()
                      else
                        let
                          val base = c * stride
                          fun dotRow (p, acc) =
                            if p >= rowEnd then acc
                            else
                              let
                                val col = Vector.sub (colIdx, p)
                                val xv = RealVector.sub (values, p)
                              in
                                dotRow (p + 1, acc + xv * Array.sub (params, base + col))
                              end
                          val z = Array.sub (params, base + numFeat) + dotRow (rowStart, 0.0)
                        in
                          Array.update (logits, c, z);
                          calcLogit (c + 1)
                        end
                    val () = calcLogit 0
                    fun findMax (c, m) =
                      if c >= numClasses then m
                      else findMax (c + 1, Real.max (m, Array.sub (logits, c)))
                    val maxZ = findMax (1, Array.sub (logits, 0))
                    fun sumExps (c, acc) =
                      if c >= numClasses then acc
                      else
                        let val e = Math.exp (Array.sub (logits, c) - maxZ)
                        in Array.update (probs, c, e); sumExps (c + 1, acc + e) end
                    val sumE = sumExps (0, 0.0)
                    val logZ = maxZ + Math.ln sumE
                    val sampleLoss = logZ - Array.sub (logits, yi)
                    fun accumGrad c =
                      if c >= numClasses then ()
                      else
                        let
                          val p = Array.sub (probs, c) / sumE
                          val err = p - (if c = yi then 1.0 else 0.0)
                          val base = c * stride
                          fun rowGrad pIdx =
                            if pIdx >= rowEnd then ()
                            else
                              let
                                val col = Vector.sub (colIdx, pIdx)
                                val xv = RealVector.sub (values, pIdx)
                              in
                                Array.update (gradOut, base + col,
                                  Array.sub (gradOut, base + col) + err * xv);
                                rowGrad (pIdx + 1)
                              end
                        in
                          Array.update (gradOut, base + numFeat,
                            Array.sub (gradOut, base + numFeat) + err);
                          rowGrad rowStart;
                          accumGrad (c + 1)
                        end
                  in
                    accumGrad 0;
                    sampleLoop (i + 1, lossAcc + sampleLoss)
                  end
              val dataLoss = sampleLoop (0, 0.0)

              (* Add L2 penalty on weights (excluding bias at index numFeat) *)
              fun regLoop (c, regAcc) =
                if c >= numClasses then regAcc
                else
                  let
                    val base = c * stride
                    fun fLoop (f, rAcc) =
                      if f >= numFeat then rAcc
                      else
                        let val wf = Array.sub (params, base + f)
                        in
                          Array.update (gradOut, base + f, Array.sub (gradOut, base + f) + l2 * wf);
                          fLoop (f + 1, rAcc + wf * wf)
                        end
                  in
                    regLoop (c + 1, fLoop (0, regAcc))
                  end
              val regSum = if l2 > 0.0 then regLoop (0, 0.0) else 0.0
            in
              dataLoss + 0.5 * l2 * regSum
            end

          (* L-BFGS two-loop recursion *)
          val mHist = 7
          val g = Array.array (dim, 0.0)
          val gNext = Array.array (dim, 0.0)
          val q = Array.array (dim, 0.0)
          val dir = Array.array (dim, 0.0)
          val wTry = Array.array (dim, 0.0)
          val lossRef = ref (evalLossGrad (w, g))
          val histRef = ref ([] : (real array * real array * real) list) (* (s, y, rho) newest first *)

          fun gradInfNorm arr =
            Array.foldl (fn (v, acc) => Real.max (acc, Real.abs v)) 0.0 arr

          fun computeDirection () =
            let
              val hist = Vector.fromList (!histRef)
              val kHist = Vector.length hist
              val alphas = Array.array (kHist, 0.0)
            in
              Array.copy {src = g, dst = q, di = 0};
              let
                fun down i =
                  if i >= kHist then ()
                  else
                    let
                      val (si, yi, rhoi) = Vector.sub (hist, i)
                      val a = rhoi * dotArr (si, q)
                    in
                      Array.update (alphas, i, a);
                      axpyArr (~a, yi, q);
                      down (i + 1)
                    end
                val () = down 0
                val gamma =
                  if kHist = 0 then 1.0
                  else
                    let
                      val (_, y0, _) = Vector.sub (hist, 0)
                      val s0y0 = dotArr (#1 (Vector.sub (hist, 0)), y0)
                      val y0y0 = dotArr (y0, y0)
                    in
                      if y0y0 > 1e~20 then s0y0 / y0y0 else 1.0
                    end
                val () = Array.modifyi (fn (idx, _) => gamma * Array.sub (q, idx)) dir
                fun up i =
                  if i < 0 then ()
                  else
                    let
                      val (si, yi, rhoi) = Vector.sub (hist, i)
                      val beta = rhoi * dotArr (yi, dir)
                      val diff = Array.sub (alphas, i) - beta
                    in
                      axpyArr (diff, si, dir);
                      up (i - 1)
                    end
              in
                up (kHist - 1);
                Array.modify (fn v => ~v) dir
              end
            end

          fun lineSearch (slope : real) : real option =
            let
              val c1 = 1e~4
              fun tryStep (step, tries) =
                if tries >= 25 then NONE
                else (
                  Array.copy {src = w, dst = wTry, di = 0};
                  axpyArr (step, dir, wTry);
                  let val fTry = evalLossGrad (wTry, gNext)
                  in
                    if Real.isFinite fTry andalso fTry <= !lossRef + c1 * step * slope then
                      SOME fTry
                    else
                      tryStep (step * 0.5, tries + 1)
                  end
                )
            in
              tryStep (1.0, 0)
            end

          fun optLoop iter =
            if iter >= maxIter orelse gradInfNorm g <= tol then ()
            else
              let
                val () = computeDirection ()
                val slope0 = dotArr (g, dir)
                val slope =
                  if slope0 >= 0.0 then (
                    histRef := [];
                    Array.copy {src = g, dst = dir, di = 0};
                    Array.modify (fn v => ~v) dir;
                    ~(dotArr (g, g))
                  ) else slope0
              in
                case lineSearch slope of
                  NONE => ()
                | SOME fNext =>
                    let
                      val sVec = Array.tabulate (dim, fn i => Array.sub (wTry, i) - Array.sub (w, i))
                      val yVecDiff = Array.tabulate (dim, fn i => Array.sub (gNext, i) - Array.sub (g, i))
                      val sy = dotArr (sVec, yVecDiff)
                    in
                      Array.copy {src = wTry, dst = w, di = 0};
                      Array.copy {src = gNext, dst = g, di = 0};
                      lossRef := fNext;
                      if sy > 1e~12 * dotArr (sVec, sVec) then
                        let
                          val newHist = (sVec, yVecDiff, 1.0 / sy) :: !histRef
                          val trimmed =
                            if List.length newHist > mHist then takeK (mHist, newHist) else newHist
                        in
                          histRef := trimmed
                        end
                      else ();
                      optLoop (iter + 1)
                    end
              end
        in
          optLoop 0;
          {
            tfidf = tfidfModel,
            labels = labels,
            numFeatures = numFeat,
            weights = Array.vector w
          }
        end
    end

  fun predictLogistic (model : logistic_classifier) (tokens : string list) : class_prediction =
    let
      val labels = #labels model
      val k = Vector.length labels
    in
      if k <= 1 then
        {label = Vector.sub (labels, 0), score = 1.0, probs = [(Vector.sub (labels, 0), 1.0)]}
      else
        let
          val mat = NlpStats.transformTfidf (#tfidf model) [tokens]
          val row = NlpStats.csrRow (mat, 0)
          val numFeat = #numFeatures model
          val stride = numFeat + 1
          val w = #weights model
          val logits =
            Array.tabulate (k, fn c =>
              let
                val base = c * stride
                val bias = Vector.sub (w, base + numFeat)
                val dot = List.foldl (fn ((col, xv), acc) => acc + xv * Vector.sub (w, base + col)) 0.0 row
              in
                bias + dot
              end)
        in
          softmaxScores (labels, logits)
        end
    end

  (* ---- VADER Sentiment Analyzer (demand-loaded lexicon + rules) ---- *)

  val bIncr = 0.293
  val bDecr = ~0.293
  val cIncr = 0.733
  val nScalar = ~0.74

  val boosterMap : real StringMap.map =
    let
      val incrs = [
        "absolutely", "amazingly", "awfully", "completely", "considerably",
        "decidedly", "deeply", "effing", "enormously", "entirely",
        "especially", "exceptionally", "extremely", "fabulously", "flipping",
        "flippin", "fricking", "frickin", "frigging", "friggin",
        "fully", "fucking", "greatly", "hella", "highly",
        "hugely", "incredibly", "intensely", "majorly", "more",
        "most", "particularly", "purely", "quite", "really",
        "remarkably", "so", "substantially", "thoroughly", "totally",
        "tremendously", "uber", "unbelievably", "unusually", "utterly", "very"
      ]
      val decrs = [
        "almost", "barely", "hardly", "kinda", "kindof",
        "kind-of", "less", "little", "marginally", "occasionally",
        "partly", "scarcely", "slightly", "somewhat", "sorta",
        "sortof", "sort-of"
      ]
      val m1 = List.foldl (fn (w, m) => StringMap.insert (m, w, bIncr)) StringMap.empty incrs
    in
      List.foldl (fn (w, m) => StringMap.insert (m, w, bDecr)) m1 decrs
    end

  val negateSet : StringSet.set =
    List.foldl (fn (w, s) => StringSet.add (s, w)) StringSet.empty [
      "aint", "arent", "cannot", "cant", "couldnt", "darent", "didnt", "doesnt",
      "ain't", "aren't", "can't", "couldn't", "daren't", "didn't", "doesn't",
      "dont", "don't", "hadnt", "hadn't", "hasnt", "hasn't", "havent", "haven't",
      "isnt", "isn't", "mightnt", "mightn't", "mustnt", "mustn't", "neednt", "needn't",
      "neither", "never", "no", "none", "nope", "nor", "not", "nothing", "nowhere",
      "oughtnt", "oughtn't", "shant", "shan't", "shouldnt", "shouldn't", "uhuh",
      "uh-uh", "wasnt", "wasn't", "werent", "weren't", "without", "wont", "won't",
      "wouldnt", "wouldn't", "rarely", "seldom", "despite"
    ]

  (* Compact ~600-entry VADER sentiment lexicon (Hutto & Gilbert 2014 scales in [-4.0, +4.0]).
     Demand-loaded lazily on first sentimentVader call; 100% 7-bit ASCII. *)
  val vaderLexicon : unit -> real StringMap.map =
    once (fn () =>
      let
        val chunks = [
          (* Emoticons & slang *)
          ":):2.0 :-):2.0 :D:2.3 :-D:2.3 ;):1.9 ;-):1.9 :P:1.5 :-P:1.5 <3:2.7 \
          \:(:~1.9 :-(:~1.9 :'(:~2.1 :/:~1.3 :-/:~1.3 :|:~0.4 D::~2.5 xD:2.2 \
          \lol:1.8 lmao:2.5 rofl:2.4 yay:2.4 woo:2.0 woohoo:2.5 hooray:2.6 \
          \wtf:~2.8 omg:0.8 sucks:~2.2 suck:~1.9 sucked:~2.0 meh:~0.6 blah:~0.8 \
          \ugh:~1.8 yuck:~2.1 ew:~1.8 yayy:2.3",
          (* Core positive adjectives & adverbs *)
          "good:1.9 great:3.1 excellent:2.7 amazing:2.8 awesome:3.1 fantastic:2.6 \
          \wonderful:2.7 terrific:2.7 superb:2.9 outstanding:3.0 brilliant:2.8 \
          \fabulous:2.4 marvelous:2.6 splendid:2.5 magnificent:2.9 phenomenal:2.9 \
          \exceptional:2.4 extraordinary:2.5 remarkable:2.1 impressive:2.1 \
          \phenomenally:2.6 nice:1.8 pleasant:2.3 lovely:2.8 fine:0.8 ok:0.9 \
          \okay:0.9 decent:1.1 solid:1.2 cool:1.3 neat:1.4 sweet:2.0 \
          \pretty:2.2 beautiful:2.9 gorgeous:3.0 stunning:2.4 attractive:1.9 \
          \charming:2.2 delightful:2.9 joyful:2.9 happy:2.7 happier:2.4 happiest:3.2 \
          \happily:2.6 glad:2.0 cheerful:2.5 merry:2.4 excited:2.1 exciting:2.2 \
          \thrilled:2.7 thrilledly:2.5 ecstatic:3.1 euphoric:3.3 elated:2.9 \
          \content:1.4 satisfied:1.8 satisfying:2.0 grateful:2.0 thankful:2.7 \
          \blessed:2.9 lucky:1.8 fortunate:1.9 proud:2.1 confident:2.2 \
          \hopeful:2.3 optimistic:2.2 enthusiastic:2.2 eager:1.5 passionate:2.0 \
          \energetic:1.9 vibrant:1.9 lively:1.9 refreshing:1.9 peaceful:2.2 \
          \calm:1.3 serene:1.8 relaxed:1.6 comfortable:1.6 cozy:1.5 safe:1.9 \
          \secure:1.4 strong:2.3 powerful:1.8 effective:1.9 efficient:1.8 \
          \capable:1.6 skilled:1.6 talented:2.1 smart:1.7 intelligent:2.0 \
          \clever:2.0 wise:2.1 insightful:1.9 creative:1.9 innovative:1.9 \
          \helpful:1.8 useful:1.9 valuable:2.1 worthy:1.9 important:0.8 \
          \meaningful:1.8 genuine:1.7 honest:2.0 sincere:1.8 loyal:2.1 \
          \faithful:1.9 reliable:1.9 trustworthy:2.2 fair:1.3 just:0.7 \
          \kind:2.4 gentle:1.9 caring:2.2 compassionate:2.2 generous:2.3 \
          \warm:0.9 friendly:2.2 welcoming:1.8 polite:1.8 respectful:1.8 \
          \courteous:1.9 gracious:2.2 humble:1.3 modest:1.1 brave:2.4 \
          \courageous:2.4 fearless:1.9 heroic:2.6 bold:1.5 noble:1.9 \
          \fun:2.3 funny:2.3 hilarious:2.7 amusing:1.6 entertaining:1.9 \
          \enjoyable:2.2 engaging:1.5 fascinating:2.1 interesting:1.7 \
          \curious:1.3 intriguing:1.6 captivating:2.1",
          (* More positive words, verbs & nouns *)
          "best:3.2 better:1.9 top:0.8 favorite:2.0 favourite:2.0 preferred:1.4 \
          \perfect:2.7 perfectly:2.7 flawless:2.5 flawlessly:2.4 ideal:2.4 \
          \superior:2.5 prime:1.3 pure:1.4 clean:1.7 fresh:1.3 bright:1.9 \
          \sunny:1.8 radiant:2.1 glowing:1.8 sparkling:1.8 vivid:1.6 \
          \rich:1.3 abundant:1.3 thriving:2.1 prosperous:2.1 successful:2.2 \
          \victorious:2.7 triumphant:2.6 winning:2.4 winner:2.8 win:2.8 \
          \won:2.7 wins:2.6 achieve:1.5 achieved:1.7 achievement:1.8 \
          \accomplish:1.8 accomplished:1.9 success:2.4 triumph:2.1 victory:2.2 \
          \gain:1.4 gained:1.4 improve:1.9 improved:2.1 improvement:1.9 \
          \progress:1.8 advance:1.3 boost:1.7 boosted:1.7 upgrade:1.5 \
          \grow:0.7 growing:0.9 flourish:2.0 thrive:2.1 prosper:2.1 \
          \love:3.2 loved:2.9 loves:2.7 loving:2.9 adore:2.6 adored:2.4 \
          \like:1.5 liked:1.8 likes:1.8 enjoy:2.2 enjoyed:2.3 enjoys:2.2 \
          \appreciate:1.7 appreciated:2.3 appreciates:1.9 admire:2.1 admired:2.3 \
          \cherish:2.1 treasure:2.0 value:1.4 respect:2.1 respected:2.0 \
          \praise:2.3 praised:2.2 compliment:2.1 congratulate:2.2 \
          \celebrate:2.7 celebrated:2.7 cheers:2.1 cheer:2.3 cheerful:2.5 \
          \smile:1.5 smiled:1.7 smiling:1.7 laugh:2.6 laughed:2.0 laughing:2.2 \
          \laughter:2.2 hug:2.1 hugged:2.0 kiss:1.8 peace:2.5 harmony:2.1 \
          \joy:2.8 delight:2.9 bliss:2.7 pleasure:2.7 paradise:3.2 heaven:2.3 \
          \heavenly:3.0 miracle:2.8 blessing:2.2 gift:1.9 reward:1.6 \
          \hope:1.9 trust:2.3 faith:1.8 grace:1.8 glory:2.5 honor:2.2 \
          \honour:2.2 pride:1.4 freedom:2.2 liberty:2.0 justice:1.6 \
          \truth:1.3 beauty:2.8 charm:2.2 elegance:2.1 magic:1.8 magical:2.1 \
          \dream:1.0 inspired:2.2 inspiring:2.4 inspire:2.1 motivate:1.6 \
          \motivated:1.8 encourage:1.8 encouraged:1.8 support:1.7 supported:1.7 \
          \help:1.7 helped:1.5 comfort:1.5 heal:1.7 healed:1.9 cure:1.8 \
          \save:2.2 saved:2.2 rescue:2.3 protect:1.6 defend:1.1 \
          \easy:1.9 easily:1.4 smooth:1.5 smoothly:1.6 simple:0.6 clear:1.6 \
          \bright:1.9 fast:1.0 quick:1.1 accurate:1.7 exact:0.9 \
          \recommend:1.5 recommended:1.5 approve:2.1 approved:2.0 agree:1.5 \
          \agreed:1.1 welcome:2.0 welcomed:1.7 invite:1.1 thank:1.5 thanks:1.9",
          (* Core negative adjectives & adverbs *)
          "bad:~2.5 worse:~2.1 worst:~3.1 awful:~2.0 terrible:~2.1 horrible:~2.5 \
          \horrific:~2.8 horrendous:~2.8 dreadful:~2.0 atrocious:~3.0 abysmal:~2.9 \
          \appalling:~2.5 pathetic:~2.2 miserable:~2.2 wretched:~2.5 dismal:~2.0 \
          \bleak:~1.8 grim:~1.8 gloomy:~0.6 dreary:~1.5 dull:~1.7 boring:~1.3 \
          \bored:~1.1 tedious:~1.5 monotonous:~1.2 tiresome:~1.7 exhausting:~1.6 \
          \exhausted:~1.5 tired:~1.9 weary:~1.7 sleepy:~0.8 lazy:~1.7 \
          \poor:~2.1 poorer:~2.2 poorest:~2.5 inferior:~1.7 substandard:~1.9 \
          \mediocre:~0.8 weak:~1.9 weaker:~2.1 weakest:~2.3 fragile:~1.1 \
          \broken:~2.1 defective:~2.0 faulty:~1.9 flawed:~1.8 useless:~1.8 \
          \worthless:~2.4 pointless:~1.8 meaningless:~1.9 futile:~1.7 hopeless:~2.0 \
          \helpless:~2.0 powerless:~1.8 incapable:~1.8 incompetent:~2.1 \
          \clumsy:~1.4 awkward:~1.2 ugly:~2.3 hideous:~2.7 nasty:~2.6 \
          \gross:~2.1 disgusting:~2.4 disgusted:~2.4 revolting:~2.4 repulsive:~2.5 \
          \vile:~3.1 foul:~2.3 filthy:~2.2 dirty:~1.9 messy:~1.5 sloppy:~1.8 \
          \rude:~2.2 impolite:~1.8 disrespectful:~2.0 arrogant:~2.2 selfish:~2.0 \
          \greedy:~1.7 cruel:~2.8 mean:~1.3 harsh:~1.9 brutal:~2.6 \
          \vicious:~2.6 wicked:~2.4 evil:~3.4 sinister:~2.2 malicious:~2.7 \
          \toxic:~2.2 poisonous:~2.2 corrupt:~2.4 dishonest:~2.2 fake:~2.1 \
          \false:~1.1 phony:~1.9 fraudulent:~2.5 deceitful:~2.0 lying:~2.4 \
          \stupid:~2.4 idiotic:~2.6 foolish:~1.1 dumb:~2.3 absurd:~1.4 \
          \ridiculous:~1.8 silly:~1.1 crazy:~1.4 insane:~1.7 mad:~2.2 \
          \angry:~2.3 furious:~2.7 enraged:~2.9 outraged:~2.5 livid:~2.4 \
          \annoyed:~1.6 annoying:~1.7 irritating:~1.8 irritated:~1.8 frustrated:~1.9 \
          \frustrating:~1.9 upset:~1.6 bitter:~1.8 resentful:~1.9 jealous:~2.0 \
          \envious:~1.8 hostile:~2.5 aggressive:~1.8 violent:~2.9",
          (* More negative emotions, verbs & nouns *)
          "sad:~2.1 sadder:~2.2 saddest:~2.4 sadly:~1.9 sorrow:~2.4 grief:~2.4 \
          \depressed:~2.3 depressing:~2.2 depression:~2.3 lonely:~2.2 alone:~1.0 \
          \unhappy:~2.2 miserable:~2.2 heartbroken:~2.7 devastated:~2.7 \
          \disappointed:~2.1 disappointing:~2.2 disappointment:~2.3 regret:~1.8 \
          \regretted:~1.9 remorse:~2.0 guilty:~1.8 ashamed:~2.1 embarrassed:~1.6 \
          \humiliated:~2.4 humiliatedly:~2.0 anxious:~1.7 anxiety:~1.9 \
          \nervous:~1.1 worried:~1.7 worry:~1.9 fearful:~2.2 afraid:~2.0 \
          \scared:~1.9 terrified:~2.5 horrifying:~2.7 frightening:~2.2 \
          \frightened:~1.9 panic:~2.3 panicked:~2.0 stressed:~1.8 stressful:~1.9 \
          \hate:~2.7 hated:~2.6 hates:~2.5 hateful:~2.8 loathe:~2.4 despise:~2.2 \
          \detest:~2.3 dislike:~1.8 disliked:~1.7 disgust:~2.5 disdain:~1.8 \
          \reject:~1.7 rejected:~2.2 refuse:~1.2 refused:~1.3 deny:~1.4 \
          \denied:~1.9 ignore:~1.1 ignored:~1.3 neglect:~2.0 neglected:~2.0 \
          \abandon:~1.9 abandoned:~2.0 betray:~2.5 betrayed:~2.8 betrayal:~2.6 \
          \cheat:~2.0 cheated:~2.2 lie:~1.8 lied:~2.1 steal:~2.2 stole:~2.1 \
          \stolen:~2.2 rob:~2.1 robbed:~2.1 kill:~3.7 killed:~3.5 killing:~3.4 \
          \murder:~3.7 murdered:~3.6 die:~2.9 died:~2.6 dead:~3.3 death:~2.9 \
          \hurt:~2.4 hurts:~2.1 hurting:~2.3 pain:~2.3 painful:~1.9 \
          \suffer:~2.2 suffered:~2.2 suffering:~2.2 agony:~2.6 torture:~2.9 \
          \wound:~1.8 injured:~2.1 sick:~1.9 ill:~1.8 disease:~1.9 \
          \poison:~2.5 harm:~2.5 harmed:~2.2 harmful:~2.1 damage:~2.2 \
          \damaged:~1.9 destroy:~2.5 destroyed:~2.5 destruction:~2.7 \
          \ruin:~1.9 ruined:~2.2 wreck:~2.1 wrecked:~2.2 crash:~1.7 crashed:~1.9 \
          \break:~1.0 broke:~1.8 fail:~2.2 failed:~2.3 fails:~2.2 failing:~2.2 \
          \failure:~2.3 lose:~1.7 lost:~1.3 loser:~2.4 loss:~1.3 defeat:~1.4 \
          \defeated:~1.9 disaster:~3.1 catastrophe:~3.4 crisis:~2.1 tragedy:~3.1 \
          \tragic:~2.4 problem:~1.7 problems:~1.7 trouble:~1.7 error:~1.7 \
          \mistake:~1.5 mistakes:~1.5 bug:~1.2 glitch:~1.1 flaw:~1.6 \
          \crime:~2.5 criminal:~2.4 war:~2.9 fight:~1.6 attack:~2.1 attacked:~2.3 \
          \threat:~2.1 threaten:~1.8 danger:~2.4 dangerous:~2.1 risk:~1.1 \
          \fear:~2.2 terror:~2.8 horror:~2.7 chaos:~2.0 confusion:~1.2 \
          \confused:~1.3 confusing:~1.3 doubt:~1.5 doubtful:~1.4 uncertain:~1.1 \
          \suspicious:~1.9 blame:~1.4 blamed:~1.5 complain:~1.5 complained:~1.5 \
          \complaint:~1.7 criticize:~1.5 criticized:~1.5 curse:~2.2 cursed:~2.0 \
          \damn:~1.7 damned:~1.8 hell:~2.2 crap:~2.0 garbage:~1.9 trash:~1.9 \
          \junk:~1.6 mess:~1.5 waste:~1.8 wasted:~2.2",
          (* Additional common evaluative terms *)
          "gladly:1.8 kindly:1.7 warmly:1.7 safely:1.5 cleanly:1.3 clearly:1.4 \
          \brilliantly:2.6 wonderfully:2.8 amazingly:2.8 fantastically:2.6 \
          \awesomely:2.8 terribly:~2.1 horribly:~2.5 awfully:~2.1 poorly:~2.1 \
          \badly:~2.1 miserably:~2.2 hopelessly:~2.0 painfully:~2.1 \
          \unfortunate:~2.0 unfortunately:~1.4 unacceptable:~2.1 unpleasant:~2.1 \
          \unfair:~2.1 unkind:~2.0 unsafe:~1.8 unstable:~1.4 unsure:~1.1 \
          \unhappy:~2.2 uncomfortable:~1.8 uninteresting:~1.4 unhelpful:~1.8 \
          \unreliable:~1.9 unworthy:~1.9 unsuccessful:~1.9 uselessly:~1.8 \
          \amazingness:2.6 greatness:2.5 goodness:2.0 happiness:2.6 kindness:2.0 \
          \strength:2.2 wisdom:2.1 courage:2.2 excellence:2.8 brilliance:2.6 \
          \sadness:~2.1 anger:~2.7 hatred:~3.2 misery:~2.4 despair:~2.6 \
          \cruelty:~2.8 stupidity:~2.4 weakness:~1.8 poverty:~1.5 famine:~2.5"
        ]
        fun parseRealVal s =
          let
            val (neg, body) =
              if String.size s > 0 andalso String.sub (s, 0) = #"~" then
                (true, String.substring (s, 1, String.size s - 1))
              else
                (false, s)
          in
            case Real.fromString body of
              SOME v => if neg then ~v else v
            | NONE => 0.0
          end
        fun insertChunk (chunk, m) =
          let
            val items = String.tokens (fn c => c = #" " orelse c = #"\n" orelse c = #"\t") chunk
          in
            List.foldl (fn (item, acc) =>
              let
                val n = String.size item
                fun findLastColon i =
                  if i < 0 then NONE
                  else if String.sub (item, i) = #":" then SOME i
                  else findLastColon (i - 1)
              in
                case findLastColon (n - 1) of
                  NONE => acc
                | SOME k =>
                    let
                      val w = CaseFold.toLowerString (String.substring (item, 0, k))
                      val v = parseRealVal (String.substring (item, k + 1, n - k - 1))
                    in
                      StringMap.insert (acc, w, v)
                    end
              end) m items
          end
      in
        List.foldl insertChunk StringMap.empty chunks
      end)

  fun isAllUpperWord (s : string) : bool =
    let
      val n = String.size s
      fun loop (i, sawAlpha) =
        if i >= n then sawAlpha
        else
          let val c = String.sub (s, i)
          in
            if c >= #"a" andalso c <= #"z" then false
            else if c >= #"A" andalso c <= #"Z" then loop (i + 1, true)
            else loop (i + 1, sawAlpha)
          end
    in
      loop (0, false)
    end

  fun hasAllCapDifferential (words : string vector) : bool =
    let
      val n = Vector.length words
      fun loop (i, allCapCount) =
        if i >= n then allCapCount > 0 andalso allCapCount < n
        else loop (i + 1, allCapCount + (if isAllUpperWord (Vector.sub (words, i)) then 1 else 0))
    in
      loop (0, 0)
    end

  fun stripEdgePunct (lex : real StringMap.map, tok : string) : string =
    if StringMap.member (lex, tok) orelse StringMap.member (lex, CaseFold.toLowerString tok) then
      tok
    else
      let
        val n = String.size tok
        fun isP c =
          c = #"." orelse c = #"," orelse c = #"!" orelse c = #"?"
          orelse c = #":" orelse c = #";" orelse c = #"\"" orelse c = #"'"
          orelse c = #"(" orelse c = #")" orelse c = #"[" orelse c = #"]"
        fun lo i = if i < n andalso isP (String.sub (tok, i)) then lo (i + 1) else i
        fun hi j = if j > 0 andalso isP (String.sub (tok, j - 1)) then hi (j - 1) else j
        val a = lo 0
        val b = hi n
        val stripped = if b <= a then tok else String.substring (tok, a, b - a)
      in
        if StringMap.member (lex, stripped) orelse StringMap.member (lex, CaseFold.toLowerString stripped) then
          stripped
        else
          stripped
      end

  fun vaderTokens (lex : real StringMap.map, text : string) : string vector =
    let
      val raw = String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r") text
      val cleaned =
        List.mapPartial (fn w =>
          let val s = stripEdgePunct (lex, w)
          in if String.size s = 0 then NONE else SOME s end) raw
    in
      Vector.fromList cleaned
    end

  fun isNegated (wordsLower : string vector, idx : int) : bool =
    let
      fun checkWord w = StringSet.member (negateSet, w)
      val neverIdiom2 =
        idx >= 2 andalso Vector.sub (wordsLower, idx - 2) = "never"
        andalso (Vector.sub (wordsLower, idx - 1) = "so"
                 orelse Vector.sub (wordsLower, idx - 1) = "this")
      val neverIdiom3 =
        idx >= 3 andalso Vector.sub (wordsLower, idx - 3) = "never"
        andalso (Vector.sub (wordsLower, idx - 2) = "so"
                 orelse Vector.sub (wordsLower, idx - 2) = "this")
    in
      if neverIdiom2 orelse neverIdiom3 then false
      else if idx >= 1 andalso checkWord (Vector.sub (wordsLower, idx - 1)) then true
      else if idx >= 2 andalso checkWord (Vector.sub (wordsLower, idx - 2)) then true
      else if idx >= 3 andalso checkWord (Vector.sub (wordsLower, idx - 3)) then true
      else if idx >= 2 andalso Vector.sub (wordsLower, idx - 1) = "least"
              andalso Vector.sub (wordsLower, idx - 2) <> "at"
              andalso Vector.sub (wordsLower, idx - 2) <> "very" then true
      else false
    end

  fun scalarIncDec (word : string, valence : real, isCapDiff : bool) : real =
    let
      val lw = CaseFold.toLowerString word
    in
      case StringMap.find (boosterMap, lw) of
        NONE => 0.0
      | SOME s =>
          let
            val s1 = if valence < 0.0 then ~s else s
            val s2 =
              if isAllUpperWord word andalso isCapDiff then
                if valence > 0.0 then s1 + cIncr else s1 - cIncr
              else
                s1
          in
            s2
          end
    end

  fun sentimentVader (text : string) : vader_score =
    let
      val () = checkInputLen text
      val lex = vaderLexicon ()
      val words = vaderTokens (lex, text)
      val n = Vector.length words
    in
      if n = 0 then {neg = 0.0, neu = 0.0, pos = 0.0, compound = 0.0}
      else
        let
          val wordsLower = Vector.map CaseFold.toLowerString words
          val capDiff = hasAllCapDifferential words
          val sentiments = Array.array (n, 0.0)

          fun computeToken i =
            if i >= n then ()
            else
              let
                val w = Vector.sub (words, i)
                val lw = Vector.sub (wordsLower, i)
                val isBooster = StringMap.member (boosterMap, lw)
              in
                if isBooster then ()
                else if lw = "kind" andalso i + 1 < n andalso Vector.sub (wordsLower, i + 1) = "of" then ()
                else
                  (case StringMap.find (lex, lw) of
                     NONE => ()
                   | SOME baseVal =>
                       let
                         val v0 =
                           if isAllUpperWord w andalso capDiff then
                             if baseVal > 0.0 then baseVal + cIncr else baseVal - cIncr
                           else
                             baseVal
                         val decays = [1.0, 0.95, 0.90]
                         fun applyBoosters (startI, accVal) =
                           let
                             fun loop (d, decList, v) =
                               case decList of
                                 [] => v
                               | dec :: rest =>
                                   if startI - d < 0 then v
                                   else
                                     let
                                       val prevW = Vector.sub (words, startI - d)
                                       val prevLw = Vector.sub (wordsLower, startI - d)
                                     in
                                       if StringMap.member (lex, prevLw) then
                                         loop (d + 1, rest, v)
                                       else
                                         let
                                           val s = scalarIncDec (prevW, v, capDiff) * dec
                                           val vNext =
                                             if d = 3 andalso prevLw = "never"
                                                andalso (Vector.sub (wordsLower, startI - 2) = "so"
                                                         orelse Vector.sub (wordsLower, startI - 2) = "this") then
                                               v * 1.5
                                             else if d = 2 andalso prevLw = "never"
                                                     andalso (Vector.sub (wordsLower, startI - 1) = "so"
                                                              orelse Vector.sub (wordsLower, startI - 1) = "this") then
                                               v * 1.25
                                             else
                                               v + s
                                         in
                                           loop (d + 1, rest, vNext)
                                         end
                                     end
                           in
                             loop (1, decays, accVal)
                           end
                         val v1 = applyBoosters (i, v0)
                         val v2 =
                           if isNegated (wordsLower, i) then
                             let
                               val hasAtLeast =
                                 i >= 2 andalso Vector.sub (wordsLower, i - 2) = "at"
                                 andalso Vector.sub (wordsLower, i - 1) = "least"
                               val hasWithoutDoubt =
                                 lw = "doubt" andalso i >= 1 andalso Vector.sub (wordsLower, i - 1) = "without"
                             in
                               if hasAtLeast orelse hasWithoutDoubt then v1 else v1 * nScalar
                             end
                           else
                             v1
                       in
                         Array.update (sentiments, i, v2)
                       end);
                computeToken (i + 1)
              end
          val () = computeToken 0

          (* Contrastive "but" check: 0.5 before "but", 1.5 after "but" *)
          val butIdxOpt =
            let
              fun findBut i =
                if i >= n then NONE
                else if Vector.sub (wordsLower, i) = "but" then SOME i
                else findBut (i + 1)
            in
              findBut 0
            end
          val () =
            case butIdxOpt of
              NONE => ()
            | SOME bi =>
                let
                  fun scale i =
                    if i >= n then ()
                    else (
                      if i < bi then Array.update (sentiments, i, Array.sub (sentiments, i) * 0.5)
                      else if i > bi then Array.update (sentiments, i, Array.sub (sentiments, i) * 1.5)
                      else ();
                      scale (i + 1)
                    )
                in
                  scale 0
                end

          val sumRaw = Array.foldl (op +) 0.0 sentiments
          val (exclamCount, qmCount) =
            let
              val len = String.size text
              fun count (i, e, q) =
                if i >= len then (e, q)
                else
                  let val c = String.sub (text, i)
                  in
                    if c = #"!" then count (i + 1, e + 1, q)
                    else if c = #"?" then count (i + 1, e, q + 1)
                    else count (i + 1, e, q)
                  end
            in
              count (0, 0, 0)
            end
          val epAmp = Real.fromInt (Int.min (4, exclamCount)) * 0.292
          val qmAmp =
            if qmCount > 1 then
              if qmCount <= 3 then Real.fromInt qmCount * 0.18 else 0.96
            else
              0.0
          val punctAmp = epAmp + qmAmp
          val sumAdjusted =
            if sumRaw > 0.0 then sumRaw + punctAmp
            else if sumRaw < 0.0 then sumRaw - punctAmp
            else sumRaw
          val compound =
            if Real.== (sumAdjusted, 0.0) then 0.0
            else sumAdjusted / Math.sqrt (sumAdjusted * sumAdjusted + 15.0)

          val (posSum, negSum, neuCount) =
            Array.foldl (fn (v, (p, ng, nu)) =>
              if v > 0.0 then (p + v + 1.0, ng, nu)
              else if v < 0.0 then (p, ng + Real.abs v + 1.0, nu)
              else (p, ng, nu + 1.0)) (0.0, 0.0, 0.0) sentiments
          val (posTotal, negTotal) =
            if posSum > negSum then (posSum + punctAmp, negSum)
            else if posSum < negSum then (posSum, negSum + punctAmp)
            else (posSum, negSum)
          val total = posTotal + negTotal + neuCount
        in
          if total <= 0.0 then {neg = 0.0, neu = 0.0, pos = 0.0, compound = 0.0}
          else {
            neg = negTotal / total,
            neu = neuCount / total,
            pos = posTotal / total,
            compound = compound
          }
        end
    end
end
