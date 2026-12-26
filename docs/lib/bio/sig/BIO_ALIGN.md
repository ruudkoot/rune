# signature BIO_ALIGN

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_ALIGN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_align\_sig.sml](../../../../lib/bio/bio_align_sig.sml) |

## Synopsis

```sml
signature BIO_ALIGN
structure BioAlign :> BIO_ALIGN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioAlign`](../str/BioAlign.md) |  | [lib/bio/bio\_align.sml](../../../../lib/bio/bio_align.sml) |

Pairwise and progressive multiple sequence alignment engine: Myers
bit-parallel Levenshtein edit distance (`edlib`), Needleman-Wunsch,
Smith-Waterman, semi-global/overlap, linear/affine Gotoh/2-piece dual-affine
gaps, Hirschberg linear-space traceback, banded/X-drop, Wavefront Alignment
(WFA), standard substitution matrices (BLOSUM/PAM/EDNAFULL/HOXD70),
Karlin-Altschul statistics, and progressive MSA.

## Contents

[Types](#types) &middot;
[Substitution Matrices](#substitution-matrices) &middot;
[Pairwise Alignment &amp; Myers Bit-Parallel](#pairwise-alignment--myers-bit-parallel) &middot;
[Progressive Multiple Sequence Alignment](#progressive-multiple-sequence-alignment)

## Interface

<pre>
signature BIO_ALIGN =
sig
  type <a href="#type-subst_matrix">subst_matrix</a>
  datatype <a href="#type-align_mode">align_mode</a> =
      <a href="#con-global">Global</a>
    | <a href="#con-local">Local</a>
    | <a href="#con-semiglobal">SemiGlobal</a>
    | <a href="#con-overlap">Overlap</a>
  datatype <a href="#type-gap_model">gap_model</a> =
      <a href="#con-lineargap">LinearGap</a> of int
    | <a href="#con-affinegap">AffineGap</a> of {<a href="#fld-affinegap.opencost">openCost</a> : int, <a href="#fld-affinegap.extendcost">extendCost</a> : int}
    | <a href="#con-dualaffinegap">DualAffineGap</a> of {
        <a href="#fld-dualaffinegap.open1">open1</a> : int, <a href="#fld-dualaffinegap.extend1">extend1</a> : int,
        <a href="#fld-dualaffinegap.open2">open2</a> : int, <a href="#fld-dualaffinegap.extend2">extend2</a> : int
      }
  datatype <a href="#type-strategy">strategy</a> =
      <a href="#con-exactdp">ExactDp</a>
    | <a href="#con-hirschberg">Hirschberg</a>
    | <a href="#con-banded">Banded</a> of {<a href="#fld-banded.bandwidth">bandwidth</a> : int}
    | <a href="#con-xdrop">XDrop</a> of {<a href="#fld-xdrop.drop">drop</a> : int}
    | <a href="#con-wavefront">Wavefront</a>
  datatype <a href="#type-myers_mode">myers_mode</a> =
      <a href="#con-myersglobal">MyersGlobal</a>
    | <a href="#con-myersinfix">MyersInfix</a>
    | <a href="#con-myersprefix">MyersPrefix</a>
  type <a href="#type-align_config">align_config</a> = {
    <a href="#fld-align_config.mode">mode</a> : align_mode,
    <a href="#fld-align_config.matrix">matrix</a> : subst_matrix,
    <a href="#fld-align_config.gaps">gaps</a> : gap_model,
    <a href="#fld-align_config.strategy">strategy</a> : strategy,
    <a href="#fld-align_config.limits">limits</a> : BioLimits.limits
  }
  datatype <a href="#type-cigar_op">cigar_op</a> =
      <a href="#con-match">Match</a> of int
    | <a href="#con-ins">Ins</a> of int
    | <a href="#con-del">Del</a> of int
    | <a href="#con-refskip">RefSkip</a> of int
    | <a href="#con-softclip">SoftClip</a> of int
    | <a href="#con-hardclip">HardClip</a> of int
    | <a href="#con-pad">Pad</a> of int
    | <a href="#con-seqmatch">SeqMatch</a> of int
    | <a href="#con-seqdiff">SeqDiff</a> of int
  type <a href="#type-alignment">alignment</a> = {
    <a href="#fld-alignment.score">score</a> : int,
    <a href="#fld-alignment.querystart">queryStart</a> : int,
    <a href="#fld-alignment.querystop">queryStop</a> : int,
    <a href="#fld-alignment.targetstart">targetStart</a> : int,
    <a href="#fld-alignment.targetstop">targetStop</a> : int,
    <a href="#fld-alignment.cigar">cigar</a> : cigar_op list,
    <a href="#fld-alignment.matches">matches</a> : int,
    <a href="#fld-alignment.mismatches">mismatches</a> : int,
    <a href="#fld-alignment.gaps">gaps</a> : int
  }
  type <a href="#type-myers_result">myers_result</a> = {
    <a href="#fld-myers_result.editdistance">editDistance</a> : int,
    <a href="#fld-myers_result.targetstart">targetStart</a> : int,
    <a href="#fld-myers_result.targetstop">targetStop</a> : int,
    <a href="#fld-myers_result.cigar">cigar</a> : cigar_op list option
  }
  type <a href="#type-karlin_altschul">karlin_altschul</a> = {
    <a href="#fld-karlin_altschul.lambda">lambda</a> : real,
    <a href="#fld-karlin_altschul.k">k</a> : real,
    <a href="#fld-karlin_altschul.bitscore">bitScore</a> : real,
    <a href="#fld-karlin_altschul.evalue">eValue</a> : real
  }
  val <a href="#val-dnasimple">dnaSimple</a> : {<a href="#fld-dnasimple.match">match</a> : int, <a href="#fld-dnasimple.mismatch">mismatch</a> : int} -&gt; subst_matrix
  val <a href="#val-ednafull">ednafull</a> : subst_matrix
  val <a href="#val-hoxd70">hoxd70</a> : subst_matrix
  val <a href="#val-blosum45">blosum45</a> : subst_matrix
  val <a href="#val-blosum50">blosum50</a> : subst_matrix
  val <a href="#val-blosum62">blosum62</a> : subst_matrix
  val <a href="#val-blosum80">blosum80</a> : subst_matrix
  val <a href="#val-blosum90">blosum90</a> : subst_matrix
  val <a href="#val-pam30">pam30</a> : subst_matrix
  val <a href="#val-pam70">pam70</a> : subst_matrix
  val <a href="#val-pam120">pam120</a> : subst_matrix
  val <a href="#val-pam250">pam250</a> : subst_matrix
  val <a href="#val-custommatrix">customMatrix</a> : {
    <a href="#fld-custommatrix.alphabet">alphabet</a> : BioSeq.alphabet,
    <a href="#fld-custommatrix.scores">scores</a> : (char * char * int) list,
    <a href="#fld-custommatrix.defaultscore">defaultScore</a> : int
  } -&gt; subst_matrix
  val <a href="#val-substscore">substScore</a> : subst_matrix * char * char -&gt; int
  val <a href="#val-align">align</a> : align_config -&gt; BioSeq.seq * BioSeq.seq -&gt; alignment
  val <a href="#val-myerseditdistance">myersEditDistance</a> : {
    <a href="#fld-myerseditdistance.mode">mode</a> : myers_mode,
    <a href="#fld-myerseditdistance.maxdistance">maxDistance</a> : int option,
    <a href="#fld-myerseditdistance.findcigar">findCigar</a> : bool
  } -&gt; BioSeq.seq * BioSeq.seq -&gt; myers_result option
  val <a href="#val-renderpairwise">renderPairwise</a> : BioSeq.seq * BioSeq.seq * alignment -&gt; {
    <a href="#fld-renderpairwise.alignedquery">alignedQuery</a> : string,
    <a href="#fld-renderpairwise.midline">midline</a> : string,
    <a href="#fld-renderpairwise.alignedtarget">alignedTarget</a> : string
  }
  val <a href="#val-karlinaltschul">karlinAltschul</a> : {
    <a href="#fld-karlinaltschul.matrix">matrix</a> : subst_matrix,
    <a href="#fld-karlinaltschul.rawscore">rawScore</a> : int,
    <a href="#fld-karlinaltschul.querylen">queryLen</a> : IntInf.int,
    <a href="#fld-karlinaltschul.dblen">dbLen</a> : IntInf.int
  } -&gt; karlin_altschul
  val <a href="#val-progressivemsa">progressiveMsa</a> : {
    <a href="#fld-progressivemsa.matrix">matrix</a> : subst_matrix,
    <a href="#fld-progressivemsa.gaps">gaps</a> : gap_model,
    <a href="#fld-progressivemsa.refineiters">refineIters</a> : int,
    <a href="#fld-progressivemsa.limits">limits</a> : BioLimits.limits
  } -&gt; (string * BioSeq.seq) list -&gt; BioMsa.msa
end
</pre>

## Types

### <a name="type-subst_matrix"></a>`subst_matrix`

```sml
type subst_matrix
```

Substitution scoring matrix over ASCII sequence symbols.

### <a name="type-align_mode"></a>`align_mode`

```sml
datatype align_mode =
    Global
  | Local
  | SemiGlobal
  | Overlap
```

Alignment locality mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-global"></a>`Global` |  | Needleman-Wunsch end-to-end alignment. |
| <a name="con-local"></a>`Local` |  | Smith-Waterman highest-scoring local substring alignment. |
| <a name="con-semiglobal"></a>`SemiGlobal` |  | Free end gaps on target (query fits inside target, infix/glocal). |
| <a name="con-overlap"></a>`Overlap` |  | Free leading/trailing end gaps for suffix-prefix overlap. |

### <a name="type-gap_model"></a>`gap_model`

```sml
datatype gap_model =
    LinearGap of int
  | AffineGap of {openCost : int, extendCost : int}
  | DualAffineGap of {
      open1 : int, extend1 : int,
      open2 : int, extend2 : int
    }
```

Gap penalty model (`gapCost(k)` for gap of length `k >= 1`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lineargap"></a>`LinearGap` | `int` | Penalty `k * ext` (`ext > 0`). |
| <a name="con-affinegap"></a>`AffineGap` | `{openCost : int, extendCost : int}` | Gotoh penalty `openCost + k * extendCost`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-affinegap.opencost"></a>`openCost` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-affinegap.extendcost"></a>`extendCost` | `int` |  |
| <a name="con-dualaffinegap"></a>`DualAffineGap` | `{ open1 : int, extend1 : int, open2 : int, extend2 : int }` | KSW2-style 2-piece concave gap penalty `min(o1 + k*e1, o2 + k*e2)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dualaffinegap.open1"></a>`open1` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dualaffinegap.extend1"></a>`extend1` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dualaffinegap.open2"></a>`open2` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dualaffinegap.extend2"></a>`extend2` | `int` |  |

### <a name="type-strategy"></a>`strategy`

```sml
datatype strategy =
    ExactDp
  | Hirschberg
  | Banded of {bandwidth : int}
  | XDrop of {drop : int}
  | Wavefront
```

Algorithmic backend / acceleration strategy for DP alignment.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exactdp"></a>`ExactDp` |  | Standard exact DP with full traceback. |
| <a name="con-hirschberg"></a>`Hirschberg` |  | Linear-space `O(min(m, n))` exact global/affine traceback. |
| <a name="con-banded"></a>`Banded` | `{bandwidth : int}` | Diagonal band `\|i - j\| <= bandwidth`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-banded.bandwidth"></a>`bandwidth` | `int` |  |
| <a name="con-xdrop"></a>`XDrop` | `{drop : int}` | Early termination when score drops `drop` below peak. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-xdrop.drop"></a>`drop` | `int` |  |
| <a name="con-wavefront"></a>`Wavefront` |  | Wavefront Alignment (WFA) in `O(n * s)` for affine gaps. |

### <a name="type-myers_mode"></a>`myers_mode`

```sml
datatype myers_mode =
    MyersGlobal
  | MyersInfix
  | MyersPrefix
```

Myers bit-parallel edit-distance locality mode (matching `edlib`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-myersglobal"></a>`MyersGlobal` |  | `NW`: global Levenshtein distance. |
| <a name="con-myersinfix"></a>`MyersInfix` |  | `HW`: semi-global query-in-target search. |
| <a name="con-myersprefix"></a>`MyersPrefix` |  | `SHW`: prefix of target matching full query. |

### <a name="type-align_config"></a>`align_config`

```sml
type align_config = {
  mode : align_mode,
  matrix : subst_matrix,
  gaps : gap_model,
  strategy : strategy,
  limits : BioLimits.limits
}
```

Complete pairwise alignment configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-align_config.mode"></a>`mode` | `align_mode` |  |
| <a name="fld-align_config.matrix"></a>`matrix` | `subst_matrix` |  |
| <a name="fld-align_config.gaps"></a>`gaps` | `gap_model` |  |
| <a name="fld-align_config.strategy"></a>`strategy` | `strategy` |  |
| <a name="fld-align_config.limits"></a>`limits` | `BioLimits.limits` |  |

### <a name="type-cigar_op"></a>`cigar_op`

```sml
datatype cigar_op =
    Match of int
  | Ins of int
  | Del of int
  | RefSkip of int
  | SoftClip of int
  | HardClip of int
  | Pad of int
  | SeqMatch of int
  | SeqDiff of int
```

SAMv1 CIGAR operation (`MIDNSHP=X`) shared with `BioSam`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-match"></a>`Match` | `int` | `M`: alignment match (sequence match or mismatch). |
| <a name="con-ins"></a>`Ins` | `int` | `I`: insertion to the reference. |
| <a name="con-del"></a>`Del` | `int` | `D`: deletion from the reference. |
| <a name="con-refskip"></a>`RefSkip` | `int` | `N`: skipped region from the reference (intron). |
| <a name="con-softclip"></a>`SoftClip` | `int` | `S`: soft clipping (clipped bases present in `seq`). |
| <a name="con-hardclip"></a>`HardClip` | `int` | `H`: hard clipping (clipped bases absent from `seq`). |
| <a name="con-pad"></a>`Pad` | `int` | `P`: silent deletion from padded reference. |
| <a name="con-seqmatch"></a>`SeqMatch` | `int` | `=`: exact sequence match. |
| <a name="con-seqdiff"></a>`SeqDiff` | `int` | `X`: sequence mismatch. |

### <a name="type-alignment"></a>`alignment`

```sml
type alignment = {
  score : int,
  queryStart : int,
  queryStop : int,
  targetStart : int,
  targetStop : int,
  cigar : cigar_op list,
  matches : int,
  mismatches : int,
  gaps : int
}
```

Pairwise alignment result with SAMv1 CIGAR and aligned coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-alignment.score"></a>`score` | `int` |  |
| <a name="fld-alignment.querystart"></a>`queryStart` | `int` |  |
| <a name="fld-alignment.querystop"></a>`queryStop` | `int` |  |
| <a name="fld-alignment.targetstart"></a>`targetStart` | `int` |  |
| <a name="fld-alignment.targetstop"></a>`targetStop` | `int` |  |
| <a name="fld-alignment.cigar"></a>`cigar` | `cigar_op list` |  |
| <a name="fld-alignment.matches"></a>`matches` | `int` |  |
| <a name="fld-alignment.mismatches"></a>`mismatches` | `int` |  |
| <a name="fld-alignment.gaps"></a>`gaps` | `int` |  |

### <a name="type-myers_result"></a>`myers_result`

```sml
type myers_result = {
  editDistance : int,
  targetStart : int,
  targetStop : int,
  cigar : cigar_op list option
}
```

Myers bit-parallel edit-distance hit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-myers_result.editdistance"></a>`editDistance` | `int` |  |
| <a name="fld-myers_result.targetstart"></a>`targetStart` | `int` |  |
| <a name="fld-myers_result.targetstop"></a>`targetStop` | `int` |  |
| <a name="fld-myers_result.cigar"></a>`cigar` | `cigar_op list option` |  |

### <a name="type-karlin_altschul"></a>`karlin_altschul`

```sml
type karlin_altschul = {
  lambda : real,
  k : real,
  bitScore : real,
  eValue : real
}
```

Karlin-Altschul local alignment significance parameters and scores.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-karlin_altschul.lambda"></a>`lambda` | `real` |  |
| <a name="fld-karlin_altschul.k"></a>`k` | `real` |  |
| <a name="fld-karlin_altschul.bitscore"></a>`bitScore` | `real` |  |
| <a name="fld-karlin_altschul.evalue"></a>`eValue` | `real` |  |

## Substitution Matrices

### <a name="val-dnasimple"></a>`dnaSimple`

```sml
val dnaSimple : {match : int, mismatch : int} -> subst_matrix
```

`dnaSimple {match, mismatch}` builds a simple DNA match/mismatch substitution matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dnasimple.match"></a>`match` | `int` |  |
| <a name="fld-dnasimple.mismatch"></a>`mismatch` | `int` |  |

### <a name="val-ednafull"></a>`ednafull`

```sml
val ednafull : subst_matrix
```

Standard NCBI EDNAFULL IUPAC nucleotide substitution matrix.

### <a name="val-hoxd70"></a>`hoxd70`

```sml
val hoxd70 : subst_matrix
```

Standard HOXD70 mammalian genomic DNA substitution matrix.

### <a name="val-blosum45"></a>`blosum45`

```sml
val blosum45 : subst_matrix
```

Standard Henikoff BLOSUM45 protein substitution matrix.

### <a name="val-blosum50"></a>`blosum50`

```sml
val blosum50 : subst_matrix
```

Standard Henikoff BLOSUM50 protein substitution matrix.

### <a name="val-blosum62"></a>`blosum62`

```sml
val blosum62 : subst_matrix
```

Standard Henikoff BLOSUM62 protein substitution matrix.

### <a name="val-blosum80"></a>`blosum80`

```sml
val blosum80 : subst_matrix
```

Standard Henikoff BLOSUM80 protein substitution matrix.

### <a name="val-blosum90"></a>`blosum90`

```sml
val blosum90 : subst_matrix
```

Standard Henikoff BLOSUM90 protein substitution matrix.

### <a name="val-pam30"></a>`pam30`

```sml
val pam30 : subst_matrix
```

Standard Dayhoff PAM30 protein substitution matrix.

### <a name="val-pam70"></a>`pam70`

```sml
val pam70 : subst_matrix
```

Standard Dayhoff PAM70 protein substitution matrix.

### <a name="val-pam120"></a>`pam120`

```sml
val pam120 : subst_matrix
```

Standard Dayhoff PAM120 protein substitution matrix.

### <a name="val-pam250"></a>`pam250`

```sml
val pam250 : subst_matrix
```

Standard Dayhoff PAM250 protein substitution matrix.

### <a name="val-custommatrix"></a>`customMatrix`

```sml
val customMatrix : {
  alphabet : BioSeq.alphabet,
  scores : (char * char * int) list,
  defaultScore : int
} -> subst_matrix
```

`customMatrix {alphabet, scores, defaultScore}` builds a custom substitution matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-custommatrix.alphabet"></a>`alphabet` | `BioSeq.alphabet` |  |
| <a name="fld-custommatrix.scores"></a>`scores` | `(char * char * int) list` |  |
| <a name="fld-custommatrix.defaultscore"></a>`defaultScore` | `int` |  |

### <a name="val-substscore"></a>`substScore`

```sml
val substScore : subst_matrix * char * char -> int
```

`substScore (m, a, b)` returns the substitution score between symbols `a` and `b`.

## Pairwise Alignment &amp; Myers Bit-Parallel

### <a name="val-align"></a>`align`

```sml
val align : align_config -> BioSeq.seq * BioSeq.seq -> alignment
```

`align cfg (query, target)` computes an optimal alignment of `query` against `target` under `cfg`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `LimitExceeded` if `m * n > #maxAlignmentCells` for dense DP, or `InvalidArgument` on incompatible strategy/model.

### <a name="val-myerseditdistance"></a>`myersEditDistance`

```sml
val myersEditDistance : {
  mode : myers_mode,
  maxDistance : int option,
  findCigar : bool
} -> BioSeq.seq * BioSeq.seq -> myers_result option
```

`myersEditDistance {mode, maxDistance, findCigar} (query, target)` runs O(mn / w) Myers bit-parallel Levenshtein distance.

Returns `NONE` if `maxDistance` is set and the edit distance exceeds it.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-myerseditdistance.mode"></a>`mode` | `myers_mode` |  |
| <a name="fld-myerseditdistance.maxdistance"></a>`maxDistance` | `int option` |  |
| <a name="fld-myerseditdistance.findcigar"></a>`findCigar` | `bool` |  |

### <a name="val-renderpairwise"></a>`renderPairwise`

```sml
val renderPairwise : BioSeq.seq * BioSeq.seq * alignment -> {
  alignedQuery : string,
  midline : string,
  alignedTarget : string
}
```

`renderPairwise (query, target, aln)` materializes gapped aligned query, midline, and target strings from `aln`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-renderpairwise.alignedquery"></a>`alignedQuery` | `string` |  |
| <a name="fld-renderpairwise.midline"></a>`midline` | `string` |  |
| <a name="fld-renderpairwise.alignedtarget"></a>`alignedTarget` | `string` |  |

### <a name="val-karlinaltschul"></a>`karlinAltschul`

```sml
val karlinAltschul : {
  matrix : subst_matrix,
  rawScore : int,
  queryLen : IntInf.int,
  dbLen : IntInf.int
} -> karlin_altschul
```

`karlinAltschul {matrix, rawScore, queryLen, dbLen}` computes Karlin-Altschul `lambda`, `K`, bit-score, and E-value.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-karlinaltschul.matrix"></a>`matrix` | `subst_matrix` |  |
| <a name="fld-karlinaltschul.rawscore"></a>`rawScore` | `int` |  |
| <a name="fld-karlinaltschul.querylen"></a>`queryLen` | `IntInf.int` |  |
| <a name="fld-karlinaltschul.dblen"></a>`dbLen` | `IntInf.int` |  |

## Progressive Multiple Sequence Alignment

### <a name="val-progressivemsa"></a>`progressiveMsa`

```sml
val progressiveMsa : {
  matrix : subst_matrix,
  gaps : gap_model,
  refineIters : int,
  limits : BioLimits.limits
} -> (string * BioSeq.seq) list -> BioMsa.msa
```

`progressiveMsa {matrix, gaps, refineIters, limits} seqs` aligns `seqs` via k-mer/pairwise guide tree and iterative profile refinement.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if fewer than 2 sequences are provided.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-progressivemsa.matrix"></a>`matrix` | `subst_matrix` |  |
| <a name="fld-progressivemsa.gaps"></a>`gaps` | `gap_model` |  |
| <a name="fld-progressivemsa.refineiters"></a>`refineIters` | `int` |  |
| <a name="fld-progressivemsa.limits"></a>`limits` | `BioLimits.limits` |  |

---

<sub>Generated by runedoc from lib/bio/bio\_align\_sig.sml; do not edit.</sub>
