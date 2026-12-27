(* N-grams, skip-grams, vocabulary builder, sparse CSR TF-IDF, Okapi BM25 / BM25+,
   and statistical collocation metrics (docs/plans/lib/nlp.md, M4).

   Implements: NLP_STATS *)
structure NlpStats :> NLP_STATS =
struct
  type vocab_options = {
    minDf : int,
    maxDf : real,
    maxFeatures : int option
  }

  type vocab = {
    terms : string vector,
    index : int StringMap.map,
    df : int vector,
    docCount : int
  }

  datatype norm =
      L1
    | L2
    | None

  type csr_matrix = {
    rows : int,
    cols : int,
    rowPtr : int vector,
    colIdx : int vector,
    values : RealVector.vector
  }

  type tfidf_options = {
    vocab : vocab_options,
    sublinearTf : bool,
    smoothIdf : bool,
    norm : norm
  }

  type tfidf_model = {
    vocab : vocab,
    idf : real vector,
    sublinearTf : bool,
    norm : norm
  }

  datatype bm25_variant =
      Okapi
    | Bm25Plus

  type bm25_options = {
    variant : bm25_variant,
    k1 : real,
    b : real,
    delta : real
  }

  type bm25_index = {
    options : bm25_options,
    numDocs : int,
    avgdl : real,
    docLens : int vector,
    postings : (int * int) vector StringMap.map
  }

  datatype collocation_metric =
      Pmi
    | Npmi
    | TScore
    | LogLikelihood
    | ChiSquare

  val ln2 = Math.ln 2.0

  fun ngrams (n : int) (xs : 'a list) : 'a list list =
    if n < 1 then
      NlpError.fail (NlpError.Format, "ngrams requires n >= 1")
    else
      let
        val v = Vector.fromList xs
        val len = Vector.length v
        fun buildAt i =
          List.tabulate (n, fn j => Vector.sub (v, i + j))
      in
        if len < n then []
        else List.tabulate (len - n + 1, buildAt)
      end

  fun skipgrams ({n, k} : {n : int, k : int}) (xs : 'a list) : 'a list list =
    if n < 1 then
      NlpError.fail (NlpError.Format, "skipgrams requires n >= 1")
    else if k < 0 then
      NlpError.fail (NlpError.Format, "skipgrams requires k >= 0")
    else if n = 1 then
      List.map (fn x => [x]) xs
    else
      let
        val v = Vector.fromList xs
        val len = Vector.length v
        fun choose (startIdx : int, maxEnd : int, rem : int, prefixRev : 'a list, acc : 'a list list) =
          if rem = 0 then List.rev prefixRev :: acc
          else
            let
              val limit = maxEnd - rem + 1
              fun loop (idx, a) =
                if idx > limit then a
                else
                  let
                    val a' = choose (idx + 1, maxEnd, rem - 1, Vector.sub (v, idx) :: prefixRev, a)
                  in
                    loop (idx + 1, a')
                  end
            in
              loop (startIdx, acc)
            end
        fun fromEach i =
          if i + n > len then []
          else
            let
              val maxEnd = Int.min (len - 1, i + n - 1 + k)
            in
              choose (i + 1, maxEnd, n - 1, [Vector.sub (v, i)], [])
            end
        fun collect (i, acc) =
          if i + n > len then List.rev acc
          else
            let
              val maxEnd = Int.min (len - 1, i + n - 1 + k)
              val acc' = choose (i + 1, maxEnd, n - 1, [Vector.sub (v, i)], acc)
            in
              collect (i + 1, acc')
            end
      in
        ignore fromEach;
        collect (0, [])
      end

  fun charNgrams (n : int) (s : string) : string list =
    if n < 1 then
      NlpError.fail (NlpError.Format, "charNgrams requires n >= 1")
    else
      let
        val byteLen = String.size s
        fun scanOffs (i, acc) =
          if i >= byteLen then Vector.fromList (List.rev (byteLen :: acc))
          else
            let val (_, w) = Utf8.next (s, i)
            in scanOffs (i + w, i :: acc) end
        val offs = scanOffs (0, [])
        val charCount = Vector.length offs - 1
      in
        if charCount < n then []
        else
          List.tabulate (charCount - n + 1, fn i =>
            let
              val lo = Vector.sub (offs, i)
              val hi = Vector.sub (offs, i + n)
            in
              String.substring (s, lo, hi - lo)
            end)
      end

  val defaultVocabOptions : vocab_options = {
    minDf = 1,
    maxDf = 1.0,
    maxFeatures = NONE
  }

  fun validateVocabOptions ({minDf, maxDf, maxFeatures} : vocab_options) : unit =
    let
      val () =
        if minDf < 1 then
          NlpError.fail (NlpError.Format, "minDf must be >= 1")
        else ()
      val () =
        if Real.isNan maxDf orelse maxDf < 0.0 then
          NlpError.fail (NlpError.Format, "maxDf must be non-negative")
        else ()
      val () =
        case maxFeatures of
          SOME k =>
            if k < 1 then NlpError.fail (NlpError.Format, "maxFeatures must be >= 1")
            else ()
        | NONE => ()
    in
      ()
    end

  fun buildVocab (opts : vocab_options) (docs : string list list) : vocab =
    let
      val () = validateVocabOptions opts
      val numDocs = List.length docs
      val maxDfLimit =
        if numDocs = 0 then 0
        else if #maxDf opts <= 1.0 then
          Real.floor (#maxDf opts * Real.fromInt numDocs + 1.0e~9)
        else
          Real.floor (#maxDf opts + 1.0e~9)

      (* Accumulate (df, totalTf) per term *)
      fun addDoc (toks : string list, acc : (int * int) StringMap.map) =
        let
          val docCounts = List.foldl
            (fn (t, m) => StringMap.insertWith (fn (a, b) => a + b) (m, t, 1))
            StringMap.empty
            toks
        in
          StringMap.foldli
            (fn (t, cnt, m) =>
              StringMap.insertWith (fn ((df1, tf1), (df2, tf2)) => (df1 + df2, tf1 + tf2))
                (m, t, (1, cnt)))
            acc
            docCounts
        end

      val allStats = List.foldl addDoc StringMap.empty docs

      val filtered =
        StringMap.foldli
          (fn (t, (df, tf), acc) =>
            if df >= #minDf opts andalso df <= maxDfLimit then
              (t, df, tf) :: acc
            else acc)
          []
          allStats

      (* filtered came from foldli so it is in reverse lexicographic order *)
      val sortedLex = List.rev filtered

      val selected =
        case #maxFeatures opts of
          NONE => sortedLex
        | SOME maxF =>
            if List.length sortedLex <= maxF then sortedLex
            else
              let
                fun byFreqDesc ((t1, _, tf1), (t2, _, tf2)) =
                  case Int.compare (tf2, tf1) of
                    EQUAL => String.compare (t1, t2)
                  | ord => ord
                val top = List.take (ListSort.sort byFreqDesc sortedLex, maxF)
              in
                ListSort.sort (fn ((t1, _, _), (t2, _, _)) => String.compare (t1, t2)) top
              end

      val vSize = List.length selected
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize NlpLimits.defaults, vSize)
      val termsVec = Vector.fromList (List.map #1 selected)
      val dfVec = Vector.fromList (List.map #2 selected)
      val idxMap =
        Vector.foldli
          (fn (i, t, m) => StringMap.insert (m, t, i))
          StringMap.empty
          termsVec
    in
      {
        terms = termsVec,
        index = idxMap,
        df = dfVec,
        docCount = numDocs
      }
    end

  fun vocabSize (v : vocab) : int = Vector.length (#terms v)
  fun vocabDocCount (v : vocab) : int = #docCount v
  fun vocabTerms (v : vocab) : string vector = #terms v
  fun vocabIndex (v : vocab, term : string) : int option = StringMap.find (#index v, term)
  fun vocabDf (v : vocab, termId : int) : int = Vector.sub (#df v, termId)

  val defaultTfidfOptions : tfidf_options = {
    vocab = defaultVocabOptions,
    sublinearTf = false,
    smoothIdf = true,
    norm = L2
  }

  fun fitTfidf (opts : tfidf_options) (docs : string list list) : tfidf_model =
    let
      val v = buildVocab (#vocab opts) docs
      val nDocs = vocabDocCount v
      val vSize = vocabSize v
      val idfVec = Vector.tabulate (vSize, fn i =>
        let
          val df = Vector.sub (#df v, i)
        in
          if #smoothIdf opts then
            Math.ln (Real.fromInt (1 + nDocs) / Real.fromInt (1 + df)) + 1.0
          else
            Math.ln (Real.fromInt nDocs / Real.fromInt df) + 1.0
        end)
    in
      {
        vocab = v,
        idf = idfVec,
        sublinearTf = #sublinearTf opts,
        norm = #norm opts
      }
    end

  fun transformTfidf (model : tfidf_model) (docs : string list list) : csr_matrix =
    let
      val v = #vocab model
      val vSize = vocabSize v
      val idfVec = #idf model
      val sublin = #sublinearTf model
      val normMode = #norm model
      val idxMap = #index v

      fun encodeDoc (toks : string list) : (int * real) list =
        let
          val counts = List.foldl
            (fn (tok, m) =>
              case StringMap.find (idxMap, tok) of
                SOME tid => IntMap.insertWith (fn (a, b) => a + b) (m, tid, 1)
              | NONE => m)
            IntMap.empty
            toks
          val raw = IntMap.foldri
            (fn (tid, cnt, acc) =>
              let
                val tf =
                  if sublin then 1.0 + Math.ln (Real.fromInt cnt)
                  else Real.fromInt cnt
                val w = tf * Vector.sub (idfVec, tid)
              in
                (tid, w) :: acc
              end)
            []
            counts
        in
          case normMode of
            None => raw
          | L1 =>
              let
                val s = List.foldl (fn ((_, w), acc) => acc + Real.abs w) 0.0 raw
              in
                if s > 0.0 then List.map (fn (tid, w) => (tid, w / s)) raw
                else raw
              end
          | L2 =>
              let
                val s2 = List.foldl (fn ((_, w), acc) => acc + w * w) 0.0 raw
                val denom = Math.sqrt s2
              in
                if denom > 0.0 then List.map (fn (tid, w) => (tid, w / denom)) raw
                else raw
              end
        end

      val rows = List.map encodeDoc docs
      val numRows = List.length rows

      fun packRows ([], ptr, ptrAcc, idxAcc, valAcc) =
            {
              rows = numRows,
              cols = vSize,
              rowPtr = Vector.fromList (List.rev (ptr :: ptrAcc)),
              colIdx = Vector.fromList (List.rev idxAcc),
              values = RealVector.fromList (List.rev valAcc)
            }
        | packRows (row :: rest, ptr, ptrAcc, idxAcc, valAcc) =
            let
              fun addEntries ([], p, ia, va) = (p, ia, va)
                | addEntries ((c, w) :: xs, p, ia, va) =
                    addEntries (xs, p + 1, c :: ia, w :: va)
              val (nextPtr, ia', va') = addEntries (row, ptr, idxAcc, valAcc)
            in
              packRows (rest, nextPtr, ptr :: ptrAcc, ia', va')
            end
    in
      packRows (rows, 0, [], [], [])
    end

  fun fitTransformTfidf (opts : tfidf_options) (docs : string list list) : tfidf_model * csr_matrix =
    let
      val model = fitTfidf opts docs
    in
      (model, transformTfidf model docs)
    end

  fun tfidfVocab (model : tfidf_model) : vocab = #vocab model
  fun tfidfIdf (model : tfidf_model) : real vector = #idf model

  fun csrRow (m : csr_matrix, rowIdx : int) : (int * real) list =
    if rowIdx < 0 orelse rowIdx >= #rows m then raise Subscript
    else
      let
        val lo = Vector.sub (#rowPtr m, rowIdx)
        val hi = Vector.sub (#rowPtr m, rowIdx + 1)
      in
        List.tabulate (hi - lo, fn k =>
          (Vector.sub (#colIdx m, lo + k), RealVector.sub (#values m, lo + k)))
      end

  fun csrToDense (m : csr_matrix) : real vector vector =
    Vector.tabulate (#rows m, fn r =>
      let
        val arr = Array.array (#cols m, 0.0)
        val row = csrRow (m, r)
      in
        List.app (fn (c, w) => Array.update (arr, c, w)) row;
        Array.vector arr
      end)

  val defaultBm25Options : bm25_options = {
    variant = Okapi,
    k1 = 1.5,
    b = 0.75,
    delta = 1.0
  }

  fun buildBm25 (opts : bm25_options) (docs : string list list) : bm25_index =
    let
      val () =
        if Real.isNan (#k1 opts) orelse #k1 opts < 0.0 then
          NlpError.fail (NlpError.Format, "BM25 k1 must be >= 0.0")
        else if Real.isNan (#b opts) orelse #b opts < 0.0 orelse #b opts > 1.0 then
          NlpError.fail (NlpError.Format, "BM25 b must be in [0.0, 1.0]")
        else if Real.isNan (#delta opts) orelse #delta opts < 0.0 then
          NlpError.fail (NlpError.Format, "BM25 delta must be >= 0.0")
        else ()

      fun addDocs ([], docId, lenAcc, totLen, postMap) =
            let
              val nDocs = docId
              val avgdl = if nDocs > 0 then Real.fromInt totLen / Real.fromInt nDocs else 0.0
              val postings = StringMap.map (fn lst => Vector.fromList (List.rev lst)) postMap
            in
              {
                options = opts,
                numDocs = nDocs,
                avgdl = avgdl,
                docLens = Vector.fromList (List.rev lenAcc),
                postings = postings
              }
            end
        | addDocs (toks :: rest, docId, lenAcc, totLen, postMap) =
            let
              val dLen = List.length toks
              val tfMap = List.foldl
                (fn (t, m) => StringMap.insertWith (fn (a, b) => a + b) (m, t, 1))
                StringMap.empty
                toks
              val postMap' = StringMap.foldli
                (fn (t, tf, pm) =>
                  StringMap.insertWith (fn (oldLst, newLst) => newLst @ oldLst)
                    (pm, t, [(docId, tf)]))
                postMap
                tfMap
            in
              addDocs (rest, docId + 1, dLen :: lenAcc, totLen + dLen, postMap')
            end
    in
      addDocs (docs, 0, [], 0, StringMap.empty)
    end

  fun bm25DocCount (idx : bm25_index) : int = #numDocs idx

  fun scoreBm25 (idx : bm25_index) (query : string list) : real vector =
    let
      val nDocs = #numDocs idx
      val avgdl = #avgdl idx
    in
      if nDocs = 0 orelse avgdl <= 0.0 then
        Vector.tabulate (nDocs, fn _ => 0.0)
      else
        let
          val opts = #options idx
          val k1 = #k1 opts
          val b = #b opts
          val delta = #delta opts
          val docLens = #docLens idx
          val scores = Array.array (nDocs, 0.0)
          fun scoreTerm (q : string) : unit =
            case StringMap.find (#postings idx, q) of
              NONE => ()
            | SOME ps =>
                let
                  val df = Vector.length ps
                  val idf =
                    case #variant opts of
                      Okapi =>
                        Math.ln (1.0 + (Real.fromInt (nDocs - df) + 0.5) / (Real.fromInt df + 0.5))
                    | Bm25Plus =>
                        Math.ln (Real.fromInt (nDocs + 1) / Real.fromInt df)
                in
                  Vector.app (fn (docId, tf) =>
                    let
                      val dl = Real.fromInt (Vector.sub (docLens, docId))
                      val rtf = Real.fromInt tf
                      val denom = rtf + k1 * (1.0 - b + b * (dl / avgdl))
                      val tfNorm = if denom > 0.0 then rtf * (k1 + 1.0) / denom else 0.0
                      val contrib =
                        case #variant opts of
                          Okapi => idf * tfNorm
                        | Bm25Plus => idf * (tfNorm + delta)
                    in
                      Array.update (scores, docId, Array.sub (scores, docId) + contrib)
                    end)
                    ps
                end
        in
          List.app scoreTerm query;
          Array.vector scores
        end
    end

  fun topKBm25 (idx : bm25_index) (k : int) (query : string list) : (int * real) list =
    if k < 0 then
      NlpError.fail (NlpError.Format, "topKBm25 requires k >= 0")
    else if k = 0 then []
    else
      let
        val scores = scoreBm25 idx query
        val matched = Vector.foldli
          (fn (docId, sc, acc) => if sc > 0.0 then (docId, sc) :: acc else acc)
          []
          scores
        fun cmp ((id1, s1), (id2, s2)) =
          case Real.compare (s2, s1) of
            EQUAL => Int.compare (id1, id2)
          | ord => ord
        val sorted = ListSort.sort cmp matched
      in
        if List.length sorted <= k then sorted
        else List.take (sorted, k)
      end

  fun log2 (x : real) : real = Math.ln x / ln2

  fun collocationScore (metric : collocation_metric) ({c12, c1, c2, n} : {c12 : int, c1 : int, c2 : int, n : int}) : real =
    let
      val () =
        if n <= 0 orelse c12 < 0 orelse c1 < c12 orelse c2 < c12 orelse c1 > n orelse c2 > n then
          NlpError.fail (NlpError.Format, "invalid collocation contingency counts")
        else ()
      val rn = Real.fromInt n
      val rc12 = Real.fromInt c12
      val rc1 = Real.fromInt c1
      val rc2 = Real.fromInt c2
      val o11 = rc12
      val o12 = rc1 - rc12
      val o21 = rc2 - rc12
      val o22 = Real.fromInt (Int.max (0, n - c1 - c2 + c12))
      val tot = o11 + o12 + o21 + o22
    in
      case metric of
        Pmi =>
          if c12 = 0 then Real.negInf
          else log2 ((rc12 * rn) / (rc1 * rc2))
      | Npmi =>
          if c12 = 0 then ~1.0
          else if c12 = n then 1.0
          else
            let
              val pmiVal = Math.ln ((rc12 * rn) / (rc1 * rc2))
              val negLogP = ~ (Math.ln (rc12 / rn))
            in
              if negLogP > 0.0 then pmiVal / negLogP else 1.0
            end
      | TScore =>
          if c12 = 0 then 0.0
          else (rc12 - (rc1 * rc2 / rn)) / Math.sqrt rc12
      | LogLikelihood =>
          let
            val r1 = o11 + o12
            val r2 = o21 + o22
            val col1 = o11 + o21
            val col2 = o12 + o22
            fun term (obs, rowSum, colSum) =
              if obs <= 0.0 orelse rowSum <= 0.0 orelse colSum <= 0.0 then 0.0
              else
                let val expVal = (rowSum * colSum) / tot
                in if expVal > 0.0 then obs * Math.ln (obs / expVal) else 0.0 end
          in
            2.0 * (term (o11, r1, col1) + term (o12, r1, col2)
                   + term (o21, r2, col1) + term (o22, r2, col2))
          end
      | ChiSquare =>
          let
            val r1 = o11 + o12
            val r2 = o21 + o22
            val col1 = o11 + o21
            val col2 = o12 + o22
            val denom = r1 * r2 * col1 * col2
          in
            if denom <= 0.0 then 0.0
            else
              let val det = o11 * o22 - o12 * o21
              in (tot * det * det) / denom end
          end
    end

  structure PairMap = OrdMapFn (
    struct
      type ord_key = string * string
      fun compare ((a1, b1), (a2, b2)) =
        case String.compare (a1, a2) of
          EQUAL => String.compare (b1, b2)
        | ord => ord
    end)

  fun extractCollocations
        (metric : collocation_metric)
        ({minFreq, topK} : {minFreq : int, topK : int})
        (docs : string list list)
      : ((string * string) * real) list =
    if minFreq < 1 then
      NlpError.fail (NlpError.Format, "extractCollocations requires minFreq >= 1")
    else if topK < 0 then
      NlpError.fail (NlpError.Format, "extractCollocations requires topK >= 0")
    else if topK = 0 then []
    else
      let
        val c1Map = ref (StringMap.empty : int StringMap.map)
        val c2Map = ref (StringMap.empty : int StringMap.map)
        val c12Map = ref (PairMap.empty : int PairMap.map)
        val totalBigrams = ref 0
        fun incStr (mRef, k) =
          mRef := StringMap.insertWith (fn (a, b) => a + b) (!mRef, k, 1)
        fun incPair (mRef, k) =
          mRef := PairMap.insertWith (fn (a, b) => a + b) (!mRef, k, 1)
        fun scanDoc [] = ()
          | scanDoc [_] = ()
          | scanDoc (a :: (rest as b :: _)) =
              (totalBigrams := !totalBigrams + 1;
               incStr (c1Map, a);
               incStr (c2Map, b);
               incPair (c12Map, (a, b));
               scanDoc rest)
        val () = List.app scanDoc docs
        val n = !totalBigrams
        val scored =
          if n = 0 then []
          else
            PairMap.foldli (fn ((w1, w2), c12, acc) =>
              if c12 < minFreq then acc
              else
                let
                  val c1 = Option.getOpt (StringMap.find (!c1Map, w1), c12)
                  val c2 = Option.getOpt (StringMap.find (!c2Map, w2), c12)
                  val sc = collocationScore metric {c12 = c12, c1 = c1, c2 = c2, n = n}
                in
                  ((w1, w2), sc) :: acc
                end)
            [] (!c12Map)
        fun cmp (((a1, b1), s1), ((a2, b2), s2)) =
          case Real.compare (s2, s1) of
            EQUAL =>
              (case String.compare (a1, a2) of
                 EQUAL => String.compare (b1, b2)
               | o1 => o1)
          | ord => ord
        val sorted = ListSort.sort cmp scored
      in
        if List.length sorted <= topK then sorted
        else List.take (sorted, topK)
      end
end
