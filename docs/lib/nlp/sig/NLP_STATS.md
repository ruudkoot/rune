# signature NLP_STATS

[Natural Language Processing](../README.md) &rsaquo; Machine learning and NLP &rsaquo; **NLP_STATS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_stats\_sig.sml](../../../../lib/nlp/nlp_stats_sig.sml) |

## Synopsis

```sml
signature NLP_STATS
structure NlpStats :> NLP_STATS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpStats`](../str/NlpStats.md) | N-grams, skip-grams, vocabulary builder, sparse CSR TF-IDF, Okapi BM25 / BM25+, and statistical collocation metrics (docs/plans/lib/nlp.md, M4). | [lib/nlp/nlp\_stats.sml](../../../../lib/nlp/nlp_stats.sml) |

N-grams, skip-grams, vocabulary builder, sparse CSR TF-IDF, Okapi BM25 / BM25+,
and statistical collocation metrics.

## Interface

<pre>
signature NLP_STATS =
sig
  type <a href="#type-vocab">vocab</a>
  type <a href="#type-vocab_options">vocab_options</a> = {
    <a href="#fld-vocab_options.mindf">minDf</a> : int,
    <a href="#fld-vocab_options.maxdf">maxDf</a> : real,
    <a href="#fld-vocab_options.maxfeatures">maxFeatures</a> : int option
  }
  datatype <a href="#type-norm">norm</a> =
      <a href="#con-l1">L1</a>
    | <a href="#con-l2">L2</a>
    | <a href="#con-none">None</a>
  type <a href="#type-csr_matrix">csr_matrix</a> = {
    <a href="#fld-csr_matrix.rows">rows</a> : int,
    <a href="#fld-csr_matrix.cols">cols</a> : int,
    <a href="#fld-csr_matrix.rowptr">rowPtr</a> : int vector,
    <a href="#fld-csr_matrix.colidx">colIdx</a> : int vector,
    <a href="#fld-csr_matrix.values">values</a> : RealVector.vector
  }
  type <a href="#type-tfidf_options">tfidf_options</a> = {
    <a href="#fld-tfidf_options.vocab">vocab</a> : vocab_options,
    <a href="#fld-tfidf_options.sublineartf">sublinearTf</a> : bool,
    <a href="#fld-tfidf_options.smoothidf">smoothIdf</a> : bool,
    <a href="#fld-tfidf_options.norm">norm</a> : norm
  }
  type <a href="#type-tfidf_model">tfidf_model</a>
  datatype <a href="#type-bm25_variant">bm25_variant</a> =
      <a href="#con-okapi">Okapi</a>
    | <a href="#con-bm25plus">Bm25Plus</a>
  type <a href="#type-bm25_options">bm25_options</a> = {
    <a href="#fld-bm25_options.variant">variant</a> : bm25_variant,
    <a href="#fld-bm25_options.k1">k1</a> : real,
    <a href="#fld-bm25_options.b">b</a> : real,
    <a href="#fld-bm25_options.delta">delta</a> : real
  }
  type <a href="#type-bm25_index">bm25_index</a>
  datatype <a href="#type-collocation_metric">collocation_metric</a> =
      <a href="#con-pmi">Pmi</a>
    | <a href="#con-npmi">Npmi</a>
    | <a href="#con-tscore">TScore</a>
    | <a href="#con-loglikelihood">LogLikelihood</a>
    | <a href="#con-chisquare">ChiSquare</a>
  val <a href="#val-ngrams">ngrams</a> : int -&gt; 'a list -&gt; 'a list list
  val <a href="#val-skipgrams">skipgrams</a> : {<a href="#fld-skipgrams.n">n</a> : int, <a href="#fld-skipgrams.k">k</a> : int} -&gt; 'a list -&gt; 'a list list
  val <a href="#val-charngrams">charNgrams</a> : int -&gt; string -&gt; string list
  val <a href="#val-defaultvocaboptions">defaultVocabOptions</a> : vocab_options
  val <a href="#val-buildvocab">buildVocab</a> : vocab_options -&gt; string list list -&gt; vocab
  val <a href="#val-vocabsize">vocabSize</a> : vocab -&gt; int
  val <a href="#val-vocabdoccount">vocabDocCount</a> : vocab -&gt; int
  val <a href="#val-vocabterms">vocabTerms</a> : vocab -&gt; string vector
  val <a href="#val-vocabindex">vocabIndex</a> : vocab * string -&gt; int option
  val <a href="#val-vocabdf">vocabDf</a> : vocab * int -&gt; int
  val <a href="#val-defaulttfidfoptions">defaultTfidfOptions</a> : tfidf_options
  val <a href="#val-fittfidf">fitTfidf</a> : tfidf_options -&gt; string list list -&gt; tfidf_model
  val <a href="#val-transformtfidf">transformTfidf</a> : tfidf_model -&gt; string list list -&gt; csr_matrix
  val <a href="#val-fittransformtfidf">fitTransformTfidf</a> : tfidf_options -&gt; string list list -&gt; tfidf_model * csr_matrix
  val <a href="#val-tfidfvocab">tfidfVocab</a> : tfidf_model -&gt; vocab
  val <a href="#val-tfidfidf">tfidfIdf</a> : tfidf_model -&gt; real vector
  val <a href="#val-csrrow">csrRow</a> : csr_matrix * int -&gt; (int * real) list
  val <a href="#val-csrtodense">csrToDense</a> : csr_matrix -&gt; real vector vector
  val <a href="#val-defaultbm25options">defaultBm25Options</a> : bm25_options
  val <a href="#val-buildbm25">buildBm25</a> : bm25_options -&gt; string list list -&gt; bm25_index
  val <a href="#val-bm25doccount">bm25DocCount</a> : bm25_index -&gt; int
  val <a href="#val-scorebm25">scoreBm25</a> : bm25_index -&gt; string list -&gt; real vector
  val <a href="#val-topkbm25">topKBm25</a> : bm25_index -&gt; int -&gt; string list -&gt; (int * real) list
  val <a href="#val-collocationscore">collocationScore</a> : collocation_metric -&gt; {<a href="#fld-collocationscore.c12">c12</a> : int, <a href="#fld-collocationscore.c1">c1</a> : int, <a href="#fld-collocationscore.c2">c2</a> : int, <a href="#fld-collocationscore.n">n</a> : int} -&gt; real
  val <a href="#val-extractcollocations">extractCollocations</a> :
    collocation_metric -&gt; {<a href="#fld-extractcollocations.minfreq">minFreq</a> : int, <a href="#fld-extractcollocations.topk">topK</a> : int} -&gt; string list list -&gt; ((string * string) * real) list
end
</pre>

### <a name="type-vocab"></a>`vocab`

```sml
type vocab
```

Filtered corpus vocabulary mapping terms to dense 0-based IDs and document frequencies.

### <a name="type-vocab_options"></a>`vocab_options`

```sml
type vocab_options = {
  minDf : int,
  maxDf : real,
  maxFeatures : int option
}
```

Vocabulary construction thresholds and cap.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vocab_options.mindf"></a>`minDf` | `int` |  |
| <a name="fld-vocab_options.maxdf"></a>`maxDf` | `real` |  |
| <a name="fld-vocab_options.maxfeatures"></a>`maxFeatures` | `int option` |  |

### <a name="type-norm"></a>`norm`

```sml
datatype norm =
    L1
  | L2
  | None
```

Normalization mode applied to each TF-IDF document row.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-l1"></a>`L1` |  |  |
| <a name="con-l2"></a>`L2` |  |  |
| <a name="con-none"></a>`None` |  |  |

### <a name="type-csr_matrix"></a>`csr_matrix`

```sml
type csr_matrix = {
  rows : int,
  cols : int,
  rowPtr : int vector,
  colIdx : int vector,
  values : RealVector.vector
}
```

Compressed Sparse Row (CSR) real matrix matching SparseMat.fromCsrReal with sorted column indices per row.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-csr_matrix.rows"></a>`rows` | `int` |  |
| <a name="fld-csr_matrix.cols"></a>`cols` | `int` |  |
| <a name="fld-csr_matrix.rowptr"></a>`rowPtr` | `int vector` |  |
| <a name="fld-csr_matrix.colidx"></a>`colIdx` | `int vector` |  |
| <a name="fld-csr_matrix.values"></a>`values` | `RealVector.vector` |  |

### <a name="type-tfidf_options"></a>`tfidf_options`

```sml
type tfidf_options = {
  vocab : vocab_options,
  sublinearTf : bool,
  smoothIdf : bool,
  norm : norm
}
```

TF-IDF vectorizer configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tfidf_options.vocab"></a>`vocab` | `vocab_options` |  |
| <a name="fld-tfidf_options.sublineartf"></a>`sublinearTf` | `bool` |  |
| <a name="fld-tfidf_options.smoothidf"></a>`smoothIdf` | `bool` |  |
| <a name="fld-tfidf_options.norm"></a>`norm` | `norm` |  |

### <a name="type-tfidf_model"></a>`tfidf_model`

```sml
type tfidf_model
```

Fitted TF-IDF model holding vocabulary and inverse document frequency weights.

### <a name="type-bm25_variant"></a>`bm25_variant`

```sml
datatype bm25_variant =
    Okapi
  | Bm25Plus
```

Scoring family for BM25 ranking.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-okapi"></a>`Okapi` |  |  |
| <a name="con-bm25plus"></a>`Bm25Plus` |  |  |

### <a name="type-bm25_options"></a>`bm25_options`

```sml
type bm25_options = {
  variant : bm25_variant,
  k1 : real,
  b : real,
  delta : real
}
```

BM25 / BM25+ hyperparameters (`k1`, `b`, and `delta` for [`Bm25Plus`](#con-bm25plus)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bm25_options.variant"></a>`variant` | `bm25_variant` |  |
| <a name="fld-bm25_options.k1"></a>`k1` | `real` |  |
| <a name="fld-bm25_options.b"></a>`b` | `real` |  |
| <a name="fld-bm25_options.delta"></a>`delta` | `real` |  |

### <a name="type-bm25_index"></a>`bm25_index`

```sml
type bm25_index
```

Inverted BM25 retrieval index over a tokenized document collection.

### <a name="type-collocation_metric"></a>`collocation_metric`

```sml
datatype collocation_metric =
    Pmi
  | Npmi
  | TScore
  | LogLikelihood
  | ChiSquare
```

Statistical association measure for bigram collocations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pmi"></a>`Pmi` |  |  |
| <a name="con-npmi"></a>`Npmi` |  |  |
| <a name="con-tscore"></a>`TScore` |  |  |
| <a name="con-loglikelihood"></a>`LogLikelihood` |  |  |
| <a name="con-chisquare"></a>`ChiSquare` |  |  |

### <a name="val-ngrams"></a>`ngrams`

```sml
val ngrams : int -> 'a list -> 'a list list
```

`ngrams n xs` returns all contiguous length-`n` subsequences of `xs`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `n < 1`.

**Example** `NlpStats.ngrams 2 ["a", "b", "c"] = [["a", "b"], ["b", "c"]]`

### <a name="val-skipgrams"></a>`skipgrams`

```sml
val skipgrams : {n : int, k : int} -> 'a list -> 'a list list
```

`skipgrams {n, k} xs` returns all length-`n` subsequences of `xs` with at most `k` total skipped elements.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `n < 1` or `k < 0`.

**Example** `NlpStats.skipgrams {n = 2, k = 1} ["a", "b", "c"] = [["a", "b"], ["a", "c"], ["b", "c"]]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-skipgrams.n"></a>`n` | `int` |  |
| <a name="fld-skipgrams.k"></a>`k` | `int` |  |

### <a name="val-charngrams"></a>`charNgrams`

```sml
val charNgrams : int -> string -> string list
```

`charNgrams n s` returns all contiguous `n`\-scalar substrings of UTF-8 string `s`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `n < 1`.

**Example** `NlpStats.charNgrams 3 "hello" = ["hel", "ell", "llo"]`

### <a name="val-defaultvocaboptions"></a>`defaultVocabOptions`

```sml
val defaultVocabOptions : vocab_options
```

Default vocabulary options (`minDf = 1`, `maxDf = 1.0`, `maxFeatures = NONE`).

**Example** `#minDf NlpStats.defaultVocabOptions = 1`

### <a name="val-buildvocab"></a>`buildVocab`

```sml
val buildVocab : vocab_options -> string list list -> vocab
```

`buildVocab opts docs` builds a deterministic sorted vocabulary from tokenized documents `docs`.

`maxDf` in `[0.0, 1.0]` acts as a document fraction; values `> 1.0` act as an absolute count.
Raises [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if bounds are invalid, or `LimitExceeded` if
vocabulary size exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `NlpStats.vocabSize (NlpStats.buildVocab NlpStats.defaultVocabOptions [["a", "b"], ["a"]]) = 2`

### <a name="val-vocabsize"></a>`vocabSize`

```sml
val vocabSize : vocab -> int
```

`vocabSize v` returns the number of terms in vocabulary `v`.

### <a name="val-vocabdoccount"></a>`vocabDocCount`

```sml
val vocabDocCount : vocab -> int
```

`vocabDocCount v` returns the number of documents indexed by `v`.

### <a name="val-vocabterms"></a>`vocabTerms`

```sml
val vocabTerms : vocab -> string vector
```

`vocabTerms v` returns the vocabulary terms ordered by their 0-based ID.

### <a name="val-vocabindex"></a>`vocabIndex`

```sml
val vocabIndex : vocab * string -> int option
```

`vocabIndex (v, term)` returns the 0-based term ID of `term` in `v`, or `NONE`.

### <a name="val-vocabdf"></a>`vocabDf`

```sml
val vocabDf : vocab * int -> int
```

`vocabDf (v, termId)` returns the document frequency of `termId` in `v`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `termId < 0` or `termId >= vocabSize v`.

### <a name="val-defaulttfidfoptions"></a>`defaultTfidfOptions`

```sml
val defaultTfidfOptions : tfidf_options
```

Default TF-IDF options (`sublinearTf = false`, `smoothIdf = true`, `norm = L2`).

**Example** `#smoothIdf NlpStats.defaultTfidfOptions`

### <a name="val-fittfidf"></a>`fitTfidf`

```sml
val fitTfidf : tfidf_options -> string list list -> tfidf_model
```

`fitTfidf opts docs` fits a vocabulary and IDF weight vector on `docs`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` or `LimitExceeded` if vocabulary construction fails.

### <a name="val-transformtfidf"></a>`transformTfidf`

```sml
val transformTfidf : tfidf_model -> string list list -> csr_matrix
```

`transformTfidf model docs` encodes `docs` as a sparse CSR TF-IDF matrix using `model`.

**Example** `#cols (NlpStats.transformTfidf (NlpStats.fitTfidf NlpStats.defaultTfidfOptions [["a", "b"]]) [["a"]]) = 2`

### <a name="val-fittransformtfidf"></a>`fitTransformTfidf`

```sml
val fitTransformTfidf : tfidf_options -> string list list -> tfidf_model * csr_matrix
```

`fitTransformTfidf opts docs` fits a TF-IDF model on `docs` and transforms `docs` in one call.

### <a name="val-tfidfvocab"></a>`tfidfVocab`

```sml
val tfidfVocab : tfidf_model -> vocab
```

`tfidfVocab model` returns the underlying vocabulary of `model`.

### <a name="val-tfidfidf"></a>`tfidfIdf`

```sml
val tfidfIdf : tfidf_model -> real vector
```

`tfidfIdf model` returns the IDF weight vector aligned to `tfidfVocab model`.

### <a name="val-csrrow"></a>`csrRow`

```sml
val csrRow : csr_matrix * int -> (int * real) list
```

`csrRow (m, rowIdx)` returns the sorted `(colIdx, value)` entries of row `rowIdx` in `m`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `rowIdx < 0` or `rowIdx >= #rows m`.

### <a name="val-csrtodense"></a>`csrToDense`

```sml
val csrToDense : csr_matrix -> real vector vector
```

`csrToDense m` materializes sparse CSR matrix `m` as a dense row-major vector of vectors.

### <a name="val-defaultbm25options"></a>`defaultBm25Options`

```sml
val defaultBm25Options : bm25_options
```

Default Okapi BM25 options (`variant = Okapi`, `k1 = 1.5`, `b = 0.75`, `delta = 1.0`).

**Example** `#variant NlpStats.defaultBm25Options = NlpStats.Okapi`

### <a name="val-buildbm25"></a>`buildBm25`

```sml
val buildBm25 : bm25_options -> string list list -> bm25_index
```

`buildBm25 opts docs` builds an inverted BM25 or BM25+ index over `docs`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `k1 < 0.0`, `b` is outside `[0.0, 1.0]`,
or `delta < 0.0`.

### <a name="val-bm25doccount"></a>`bm25DocCount`

```sml
val bm25DocCount : bm25_index -> int
```

`bm25DocCount idx` returns the number of documents in `idx`.

### <a name="val-scorebm25"></a>`scoreBm25`

```sml
val scoreBm25 : bm25_index -> string list -> real vector
```

`scoreBm25 idx query` computes relevance scores for every document in `idx` against `query`.

**Example** `Vector.length (NlpStats.scoreBm25 (NlpStats.buildBm25 NlpStats.defaultBm25Options [["cat"], ["dog"]]) ["cat"]) = 2`

### <a name="val-topkbm25"></a>`topKBm25`

```sml
val topKBm25 : bm25_index -> int -> string list -> (int * real) list
```

`topKBm25 idx k query` returns up to `k` matching `(docId, score)` pairs ordered by descending score.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `k < 0`.

**Example** `case NlpStats.topKBm25 (NlpStats.buildBm25 NlpStats.defaultBm25Options [["a"], ["b"]]) 1 ["b"] of [(1, _)] => true | _ => false`

### <a name="val-collocationscore"></a>`collocationScore`

```sml
val collocationScore : collocation_metric -> {c12 : int, c1 : int, c2 : int, n : int} -> real
```

`collocationScore metric counts` computes statistical association score `metric` from 2x2 counts.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `n <= 0` or counts violate
`0 <= c12 <= c1, c2 <= n` or `c1 + c2 - c12 > n`.

**Example** `NlpStats.collocationScore NlpStats.Pmi {c12 = 10, c1 = 10, c2 = 10, n = 100} > 3.0`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-collocationscore.c12"></a>`c12` | `int` |  |
| <a name="fld-collocationscore.c1"></a>`c1` | `int` |  |
| <a name="fld-collocationscore.c2"></a>`c2` | `int` |  |
| <a name="fld-collocationscore.n"></a>`n` | `int` |  |

### <a name="val-extractcollocations"></a>`extractCollocations`

```sml
val extractCollocations :
  collocation_metric -> {minFreq : int, topK : int} -> string list list -> ((string * string) * real) list
```

`extractCollocations metric opts docs` scores adjacent bigrams in `docs` meeting `minFreq` and returns the top `topK`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `minFreq < 1` or `topK < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractcollocations.minfreq"></a>`minFreq` | `int` |  |
| <a name="fld-extractcollocations.topk"></a>`topK` | `int` |  |

## See also

[`NLP_SEGMENT`](../sig/NLP_SEGMENT.md), [`NLP_LIMITS`](../sig/NLP_LIMITS.md), [`NLP_ERROR`](../sig/NLP_ERROR.md)

---

<sub>Generated by runedoc from lib/nlp/nlp\_stats\_sig.sml; do not edit.</sub>
