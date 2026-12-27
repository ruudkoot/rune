(* N-grams, skip-grams, vocabulary builder, sparse CSR TF-IDF, Okapi BM25 / BM25+,
   and statistical collocation metrics.

   Area: Machine learning and NLP

   See also: `NLP_SEGMENT`, `NLP_LIMITS`, `NLP_ERROR` *)
signature NLP_STATS =
sig
  (* Filtered corpus vocabulary mapping terms to dense 0-based IDs and document frequencies. *)
  type vocab

  (* Vocabulary construction thresholds and cap. *)
  type vocab_options = {
    minDf : int,
    maxDf : real,
    maxFeatures : int option
  }

  (* Normalization mode applied to each TF-IDF document row. *)
  datatype norm =
      L1
    | L2
    | None

  (* Compressed Sparse Row (CSR) real matrix matching SparseMat.fromCsrReal with sorted column indices per row. *)
  type csr_matrix = {
    rows : int,
    cols : int,
    rowPtr : int vector,
    colIdx : int vector,
    values : RealVector.vector
  }

  (* TF-IDF vectorizer configuration. *)
  type tfidf_options = {
    vocab : vocab_options,
    sublinearTf : bool,
    smoothIdf : bool,
    norm : norm
  }

  (* Fitted TF-IDF model holding vocabulary and inverse document frequency weights. *)
  type tfidf_model

  (* Scoring family for BM25 ranking. *)
  datatype bm25_variant =
      Okapi
    | Bm25Plus

  (* BM25 / BM25+ hyperparameters (`k1`, `b`, and `delta` for `Bm25Plus`). *)
  type bm25_options = {
    variant : bm25_variant,
    k1 : real,
    b : real,
    delta : real
  }

  (* Inverted BM25 retrieval index over a tokenized document collection. *)
  type bm25_index

  (* Statistical association measure for bigram collocations. *)
  datatype collocation_metric =
      Pmi
    | Npmi
    | TScore
    | LogLikelihood
    | ChiSquare

  (* `ngrams n xs` returns all contiguous length-`n` subsequences of `xs`.

     Raises: `NlpError.Error` with `Format` if `n < 1`.

     Example: `NlpStats.ngrams 2 ["a", "b", "c"] = [["a", "b"], ["b", "c"]]` *)
  val ngrams : int -> 'a list -> 'a list list

  (* `skipgrams {n, k} xs` returns all length-`n` subsequences of `xs` with at most `k` total skipped elements.

     Raises: `NlpError.Error` with `Format` if `n < 1` or `k < 0`.

     Example: `NlpStats.skipgrams {n = 2, k = 1} ["a", "b", "c"] = [["a", "b"], ["a", "c"], ["b", "c"]]` *)
  val skipgrams : {n : int, k : int} -> 'a list -> 'a list list

  (* `charNgrams n s` returns all contiguous `n`-scalar substrings of UTF-8 string `s`.

     Raises: `NlpError.Error` with `Format` if `n < 1`.

     Example: `NlpStats.charNgrams 3 "hello" = ["hel", "ell", "llo"]` *)
  val charNgrams : int -> string -> string list

  (* Default vocabulary options (`minDf = 1`, `maxDf = 1.0`, `maxFeatures = NONE`).

     Example: `#minDf NlpStats.defaultVocabOptions = 1` *)
  val defaultVocabOptions : vocab_options

  (* `buildVocab opts docs` builds a deterministic sorted vocabulary from tokenized documents `docs`.

     `maxDf` in `[0.0, 1.0]` acts as a document fraction; values `> 1.0` act as an absolute count.
     Raises `NlpError.Error` with `Format` if bounds are invalid, or `LimitExceeded` if
     vocabulary size exceeds `NlpLimits.defaults`.

     Example: `NlpStats.vocabSize (NlpStats.buildVocab NlpStats.defaultVocabOptions [["a", "b"], ["a"]]) = 2` *)
  val buildVocab : vocab_options -> string list list -> vocab

  (* `vocabSize v` returns the number of terms in vocabulary `v`. *)
  val vocabSize : vocab -> int

  (* `vocabDocCount v` returns the number of documents indexed by `v`. *)
  val vocabDocCount : vocab -> int

  (* `vocabTerms v` returns the vocabulary terms ordered by their 0-based ID. *)
  val vocabTerms : vocab -> string vector

  (* `vocabIndex (v, term)` returns the 0-based term ID of `term` in `v`, or `NONE`. *)
  val vocabIndex : vocab * string -> int option

  (* `vocabDf (v, termId)` returns the document frequency of `termId` in `v`.

     Raises: `Subscript` if `termId < 0` or `termId >= vocabSize v`. *)
  val vocabDf : vocab * int -> int

  (* Default TF-IDF options (`sublinearTf = false`, `smoothIdf = true`, `norm = L2`).

     Example: `#smoothIdf NlpStats.defaultTfidfOptions` *)
  val defaultTfidfOptions : tfidf_options

  (* `fitTfidf opts docs` fits a vocabulary and IDF weight vector on `docs`.

     Raises: `NlpError.Error` with `Format` or `LimitExceeded` if vocabulary construction fails. *)
  val fitTfidf : tfidf_options -> string list list -> tfidf_model

  (* `transformTfidf model docs` encodes `docs` as a sparse CSR TF-IDF matrix using `model`.

     Example: `#cols (NlpStats.transformTfidf (NlpStats.fitTfidf NlpStats.defaultTfidfOptions [["a", "b"]]) [["a"]]) = 2` *)
  val transformTfidf : tfidf_model -> string list list -> csr_matrix

  (* `fitTransformTfidf opts docs` fits a TF-IDF model on `docs` and transforms `docs` in one call. *)
  val fitTransformTfidf : tfidf_options -> string list list -> tfidf_model * csr_matrix

  (* `tfidfVocab model` returns the underlying vocabulary of `model`. *)
  val tfidfVocab : tfidf_model -> vocab

  (* `tfidfIdf model` returns the IDF weight vector aligned to `tfidfVocab model`. *)
  val tfidfIdf : tfidf_model -> real vector

  (* `csrRow (m, rowIdx)` returns the sorted `(colIdx, value)` entries of row `rowIdx` in `m`.

     Raises: `Subscript` if `rowIdx < 0` or `rowIdx >= #rows m`. *)
  val csrRow : csr_matrix * int -> (int * real) list

  (* `csrToDense m` materializes sparse CSR matrix `m` as a dense row-major vector of vectors. *)
  val csrToDense : csr_matrix -> real vector vector

  (* Default Okapi BM25 options (`variant = Okapi`, `k1 = 1.5`, `b = 0.75`, `delta = 1.0`).

     Example: `#variant NlpStats.defaultBm25Options = NlpStats.Okapi` *)
  val defaultBm25Options : bm25_options

  (* `buildBm25 opts docs` builds an inverted BM25 or BM25+ index over `docs`.

     Raises: `NlpError.Error` with `Format` if `k1 < 0.0`, `b` is outside `[0.0, 1.0]`,
     or `delta < 0.0`. *)
  val buildBm25 : bm25_options -> string list list -> bm25_index

  (* `bm25DocCount idx` returns the number of documents in `idx`. *)
  val bm25DocCount : bm25_index -> int

  (* `scoreBm25 idx query` computes relevance scores for every document in `idx` against `query`.

     Example: `Vector.length (NlpStats.scoreBm25 (NlpStats.buildBm25 NlpStats.defaultBm25Options [["cat"], ["dog"]]) ["cat"]) = 2` *)
  val scoreBm25 : bm25_index -> string list -> real vector

  (* `topKBm25 idx k query` returns up to `k` matching `(docId, score)` pairs ordered by descending score.

     Raises: `NlpError.Error` with `Format` if `k < 0`.

     Example: `case NlpStats.topKBm25 (NlpStats.buildBm25 NlpStats.defaultBm25Options [["a"], ["b"]]) 1 ["b"] of [(1, _)] => true | _ => false` *)
  val topKBm25 : bm25_index -> int -> string list -> (int * real) list

  (* `collocationScore metric counts` computes statistical association score `metric` from 2x2 counts.

     Raises: `NlpError.Error` with `Format` if `n <= 0` or counts violate
     `0 <= c12 <= c1, c2 <= n` or `c1 + c2 - c12 > n`.

     Example: `NlpStats.collocationScore NlpStats.Pmi {c12 = 10, c1 = 10, c2 = 10, n = 100} > 3.0` *)
  val collocationScore : collocation_metric -> {c12 : int, c1 : int, c2 : int, n : int} -> real

  (* `extractCollocations metric opts docs` scores adjacent bigrams in `docs` meeting `minFreq` and returns the top `topK`.

     Raises: `NlpError.Error` with `Format` if `minFreq < 1` or `topK < 0`. *)
  val extractCollocations :
    collocation_metric -> {minFreq : int, topK : int} -> string list list -> ((string * string) * real) list
end
