# signature BIO_FM_INDEX

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_FM_INDEX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_fm\_index\_sig.sml](../../../../lib/bio/bio_fm_index_sig.sml) |

## Synopsis

```sml
signature BIO_FM_INDEX
structure BioFmIndex :> BIO_FM_INDEX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioFmIndex`](../str/BioFmIndex.md) |  | [lib/bio/bio\_fm\_index.sml](../../../../lib/bio/bio_fm_index.sml) |

Full-text and k-mer sequence indexing: O(n) SA-IS suffix array, Kasai LCP
array, Burrows-Wheeler Transform (BWT), sampled FM-index with backward
search and seed-and-extend approximate search, minimizer hash indexes, and
Position Weight Matrix (PWM / PSSM) motif scanning with exact DP p-values.

## Contents

[Types](#types) &middot;
[SA-IS Suffix Array, LCP &amp; BWT](#sa-is-suffix-array-lcp--bwt) &middot;
[FM-Index](#fm-index) &middot;
[Minimizer Index](#minimizer-index) &middot;
[PWM / PSSM Motif Scanning](#pwm--pssm-motif-scanning)

## Interface

<pre>
signature BIO_FM_INDEX =
sig
  type <a href="#type-fm_index">fm_index</a>
  type <a href="#type-minimizer_index">minimizer_index</a>
  type <a href="#type-search_hit">search_hit</a> = {
    <a href="#fld-search_hit.pos">pos</a> : int,
    <a href="#fld-search_hit.length">length</a> : int,
    <a href="#fld-search_hit.editdistance">editDistance</a> : int,
    <a href="#fld-search_hit.isreverse">isReverse</a> : bool
  }
  type <a href="#type-pwm">pwm</a>
  type <a href="#type-motif_hit">motif_hit</a> = {
    <a href="#fld-motif_hit.pos">pos</a> : int,
    <a href="#fld-motif_hit.strand">strand</a> : BioCoord.strand,
    <a href="#fld-motif_hit.score">score</a> : real,
    <a href="#fld-motif_hit.pvalue">pValue</a> : real
  }
  val <a href="#val-suffixarray">suffixArray</a> : Word8Vector.vector -&gt; int vector
  val <a href="#val-lcparray">lcpArray</a> : Word8Vector.vector * int vector -&gt; int vector
  val <a href="#val-bwt">bwt</a> : Word8Vector.vector -&gt; {<a href="#fld-bwt.bwt">bwt</a> : Word8Vector.vector, <a href="#fld-bwt.primaryindex">primaryIndex</a> : int}
  val <a href="#val-invertbwt">invertBwt</a> : {<a href="#fld-invertbwt.bwt">bwt</a> : Word8Vector.vector, <a href="#fld-invertbwt.primaryindex">primaryIndex</a> : int} -&gt; Word8Vector.vector
  val <a href="#val-buildfmindex">buildFmIndex</a> : {<a href="#fld-buildfmindex.occsamplerate">occSampleRate</a> : int, <a href="#fld-buildfmindex.sasamplerate">saSampleRate</a> : int} -&gt; BioSeq.seq -&gt; fm_index
  val <a href="#val-fmlength">fmLength</a> : fm_index -&gt; int
  val <a href="#val-fmcount">fmCount</a> : fm_index * BioSeq.seq -&gt; int
  val <a href="#val-fmlocate">fmLocate</a> : fm_index * BioSeq.seq -&gt; int list
  val <a href="#val-fmsearchapprox">fmSearchApprox</a> : {
    <a href="#fld-fmsearchapprox.maxedits">maxEdits</a> : int,
    <a href="#fld-fmsearchapprox.checkrevcomp">checkRevComp</a> : bool
  } -&gt; fm_index * BioSeq.seq -&gt; search_hit list
  val <a href="#val-buildminimizerindex">buildMinimizerIndex</a> : {<a href="#fld-buildminimizerindex.k">k</a> : int, <a href="#fld-buildminimizerindex.w">w</a> : int, <a href="#fld-buildminimizerindex.canonical">canonical</a> : bool} -&gt; BioSeq.seq vector -&gt; minimizer_index
  val <a href="#val-queryminimizers">queryMinimizers</a> : minimizer_index * BioSeq.seq -&gt; {
    <a href="#fld-queryminimizers.targetidx">targetIdx</a> : int,
    <a href="#fld-queryminimizers.targetpos">targetPos</a> : int,
    <a href="#fld-queryminimizers.querypos">queryPos</a> : int,
    <a href="#fld-queryminimizers.samestrand">sameStrand</a> : bool
  } list
  val <a href="#val-pwmfromcounts">pwmFromCounts</a> : {
    <a href="#fld-pwmfromcounts.alphabet">alphabet</a> : BioSeq.alphabet,
    <a href="#fld-pwmfromcounts.counts">counts</a> : (char * real) list vector,
    <a href="#fld-pwmfromcounts.background">background</a> : (char * real) list,
    <a href="#fld-pwmfromcounts.pseudocount">pseudocount</a> : real
  } -&gt; pwm
  val <a href="#val-pwmfrommsa">pwmFromMsa</a> : {<a href="#fld-pwmfrommsa.background">background</a> : (char * real) list, <a href="#fld-pwmfrommsa.pseudocount">pseudocount</a> : real} -&gt; BioMsa.msa -&gt; pwm
  val <a href="#val-pwmlength">pwmLength</a> : pwm -&gt; int
  val <a href="#val-pwmthresholdforpvalue">pwmThresholdForPValue</a> : pwm * real -&gt; real
  val <a href="#val-scanpwm">scanPwm</a> : {<a href="#fld-scanpwm.pvaluethreshold">pValueThreshold</a> : real, <a href="#fld-scanpwm.bothstrands">bothStrands</a> : bool} -&gt; pwm * BioSeq.seq -&gt; motif_hit list
end
</pre>

## Types

### <a name="type-fm_index"></a>`fm_index`

```sml
type fm_index
```

Immutable compressed FM-index over a text or concatenated reference genome.

### <a name="type-minimizer_index"></a>`minimizer_index`

```sml
type minimizer_index
```

Immutable minimizer / syncmer seed index mapping 64-bit hashes to `(seqIdx, pos, isRev)` anchors.

### <a name="type-search_hit"></a>`search_hit`

```sml
type search_hit = {
  pos : int,
  length : int,
  editDistance : int,
  isReverse : bool
}
```

Seed-and-extend match returned by approximate search or minimizer chaining.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-search_hit.pos"></a>`pos` | `int` |  |
| <a name="fld-search_hit.length"></a>`length` | `int` |  |
| <a name="fld-search_hit.editdistance"></a>`editDistance` | `int` |  |
| <a name="fld-search_hit.isreverse"></a>`isReverse` | `bool` |  |

### <a name="type-pwm"></a>`pwm`

```sml
type pwm
```

Position Weight Matrix / Position-Specific Scoring Matrix for DNA or protein motif scanning.

### <a name="type-motif_hit"></a>`motif_hit`

```sml
type motif_hit = {
  pos : int,
  strand : BioCoord.strand,
  score : real,
  pValue : real
}
```

Single PWM motif hit exceeding a score or p-value threshold.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-motif_hit.pos"></a>`pos` | `int` |  |
| <a name="fld-motif_hit.strand"></a>`strand` | `BioCoord.strand` |  |
| <a name="fld-motif_hit.score"></a>`score` | `real` |  |
| <a name="fld-motif_hit.pvalue"></a>`pValue` | `real` |  |

## SA-IS Suffix Array, LCP &amp; BWT

### <a name="val-suffixarray"></a>`suffixArray`

```sml
val suffixArray : Word8Vector.vector -> int vector
```

`suffixArray s` computes the exact 0-based suffix array of `s` in O(n) time via SA-IS.

### <a name="val-lcparray"></a>`lcpArray`

```sml
val lcpArray : Word8Vector.vector * int vector -> int vector
```

`lcpArray (s, sa)` computes the Longest Common Prefix array from `(s, sa)` in O(n) time via Kasai's algorithm.

### <a name="val-bwt"></a>`bwt`

```sml
val bwt : Word8Vector.vector -> {bwt : Word8Vector.vector, primaryIndex : int}
```

`bwt s` computes the Burrows-Wheeler Transform and primary index of `s`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bwt.bwt"></a>`bwt` | `Word8Vector.vector` |  |
| <a name="fld-bwt.primaryindex"></a>`primaryIndex` | `int` |  |

### <a name="val-invertbwt"></a>`invertBwt`

```sml
val invertBwt : {bwt : Word8Vector.vector, primaryIndex : int} -> Word8Vector.vector
```

`invertBwt {bwt, primaryIndex}` reconstructs the original byte vector in O(n) time via LF-mapping.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-invertbwt.bwt"></a>`bwt` | `Word8Vector.vector` |  |
| <a name="fld-invertbwt.primaryindex"></a>`primaryIndex` | `int` |  |

## FM-Index

### <a name="val-buildfmindex"></a>`buildFmIndex`

```sml
val buildFmIndex : {occSampleRate : int, saSampleRate : int} -> BioSeq.seq -> fm_index
```

`buildFmIndex {occSampleRate, saSampleRate} seq` constructs a sampled FM-index over `seq`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if sample rates are `<= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildfmindex.occsamplerate"></a>`occSampleRate` | `int` |  |
| <a name="fld-buildfmindex.sasamplerate"></a>`saSampleRate` | `int` |  |

### <a name="val-fmlength"></a>`fmLength`

```sml
val fmLength : fm_index -> int
```

`fmLength idx` returns the indexed sequence length.

### <a name="val-fmcount"></a>`fmCount`

```sml
val fmCount : fm_index * BioSeq.seq -> int
```

`fmCount (idx, pattern)` counts exact occurrences of `pattern` in O(\|pattern\|) via backward search.

### <a name="val-fmlocate"></a>`fmLocate`

```sml
val fmLocate : fm_index * BioSeq.seq -> int list
```

`fmLocate (idx, pattern)` locates all 0-based start offsets of `pattern` in `idx`.

### <a name="val-fmsearchapprox"></a>`fmSearchApprox`

```sml
val fmSearchApprox : {
  maxEdits : int,
  checkRevComp : bool
} -> fm_index * BioSeq.seq -> search_hit list
```

`fmSearchApprox {maxEdits, checkRevComp} (idx, pattern)` finds all approximate occurrences within `maxEdits` using pigeonhole seeds + Myers verification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fmsearchapprox.maxedits"></a>`maxEdits` | `int` |  |
| <a name="fld-fmsearchapprox.checkrevcomp"></a>`checkRevComp` | `bool` |  |

## Minimizer Index

### <a name="val-buildminimizerindex"></a>`buildMinimizerIndex`

```sml
val buildMinimizerIndex : {k : int, w : int, canonical : bool} -> BioSeq.seq vector -> minimizer_index
```

`buildMinimizerIndex {k, w, canonical} seqs` indexes `(w, k)`\-minimizers across `seqs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildminimizerindex.k"></a>`k` | `int` |  |
| <a name="fld-buildminimizerindex.w"></a>`w` | `int` |  |
| <a name="fld-buildminimizerindex.canonical"></a>`canonical` | `bool` |  |

### <a name="val-queryminimizers"></a>`queryMinimizers`

```sml
val queryMinimizers : minimizer_index * BioSeq.seq -> {
  targetIdx : int,
  targetPos : int,
  queryPos : int,
  sameStrand : bool
} list
```

`queryMinimizers (idx, query)` returns `(targetIdx, targetPos, queryPos, sameStrand)` seed anchors for `query`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-queryminimizers.targetidx"></a>`targetIdx` | `int` |  |
| <a name="fld-queryminimizers.targetpos"></a>`targetPos` | `int` |  |
| <a name="fld-queryminimizers.querypos"></a>`queryPos` | `int` |  |
| <a name="fld-queryminimizers.samestrand"></a>`sameStrand` | `bool` |  |

## PWM / PSSM Motif Scanning

### <a name="val-pwmfromcounts"></a>`pwmFromCounts`

```sml
val pwmFromCounts : {
  alphabet : BioSeq.alphabet,
  counts : (char * real) list vector,
  background : (char * real) list,
  pseudocount : real
} -> pwm
```

`pwmFromCounts {alphabet, counts, background, pseudocount}` builds a log-odds PWM from position count columns.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if `counts` is empty or invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pwmfromcounts.alphabet"></a>`alphabet` | `BioSeq.alphabet` |  |
| <a name="fld-pwmfromcounts.counts"></a>`counts` | `(char * real) list vector` |  |
| <a name="fld-pwmfromcounts.background"></a>`background` | `(char * real) list` |  |
| <a name="fld-pwmfromcounts.pseudocount"></a>`pseudocount` | `real` |  |

### <a name="val-pwmfrommsa"></a>`pwmFromMsa`

```sml
val pwmFromMsa : {background : (char * real) list, pseudocount : real} -> BioMsa.msa -> pwm
```

`pwmFromMsa {background, pseudocount} m` constructs a log-odds PWM directly from `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pwmfrommsa.background"></a>`background` | `(char * real) list` |  |
| <a name="fld-pwmfrommsa.pseudocount"></a>`pseudocount` | `real` |  |

### <a name="val-pwmlength"></a>`pwmLength`

```sml
val pwmLength : pwm -> int
```

`pwmLength p` returns the motif width in residues.

### <a name="val-pwmthresholdforpvalue"></a>`pwmThresholdForPValue`

```sml
val pwmThresholdForPValue : pwm * real -> real
```

`pwmThresholdForPValue (p, alpha)` computes the exact score threshold achieving background p-value `<= alpha` via score-distribution DP.

### <a name="val-scanpwm"></a>`scanPwm`

```sml
val scanPwm : {pValueThreshold : real, bothStrands : bool} -> pwm * BioSeq.seq -> motif_hit list
```

`scanPwm {pValueThreshold, bothStrands} (p, seq)` scans `seq` and returns all motif hits meeting `pValueThreshold`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scanpwm.pvaluethreshold"></a>`pValueThreshold` | `real` |  |
| <a name="fld-scanpwm.bothstrands"></a>`bothStrands` | `bool` |  |

---

<sub>Generated by runedoc from lib/bio/bio\_fm\_index\_sig.sml; do not edit.</sub>
