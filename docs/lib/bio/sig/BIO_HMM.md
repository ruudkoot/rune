# signature BIO_HMM

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_HMM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_hmm\_sig.sml](../../../../lib/bio/bio_hmm_sig.sml) |

## Synopsis

```sml
signature BIO_HMM
structure BioHmm :> BIO_HMM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioHmm`](../str/BioHmm.md) |  | [lib/bio/bio\_hmm.sml](../../../../lib/bio/bio_hmm.sml) |

HMMER3 Plan-7 Profile Hidden Markov Models: construction from [`BioMsa.msa`](../sig/BIO_MSA.md#type-msa),
HMMER3 `.hmm` text parser/writer, Viterbi, Forward, Backward, posterior
state decoding, log-odds bit-scores, and Baum-Welch parameter estimation.

## Contents

[Types](#types) &middot;
[Construction &amp; HMMER3 .hmm Codec](#construction--hmmer3-hmm-codec) &middot;
[Scoring, Decoding &amp; Baum-Welch](#scoring-decoding--baum-welch)

## Interface

<pre>
signature BIO_HMM =
sig
  type <a href="#type-profile">profile</a>
  datatype <a href="#type-state">state</a> =
      <a href="#con-statematch">StateMatch</a> of int
    | <a href="#con-stateinsert">StateInsert</a> of int
    | <a href="#con-statedelete">StateDelete</a> of int
    | <a href="#con-stateflankn">StateFlankN</a>
    | <a href="#con-stateflankc">StateFlankC</a>
    | <a href="#con-stateflankj">StateFlankJ</a>
  datatype <a href="#type-score_mode">score_mode</a> =
      <a href="#con-localunihit">LocalUniHit</a>
    | <a href="#con-localmultihit">LocalMultiHit</a>
    | <a href="#con-glocalunihit">GlocalUniHit</a>
  type <a href="#type-viterbi_result">viterbi_result</a> = {
    <a href="#fld-viterbi_result.logoddsbits">logOddsBits</a> : real,
    <a href="#fld-viterbi_result.path">path</a> : state vector,
    <a href="#fld-viterbi_result.seqstart">seqStart</a> : int,
    <a href="#fld-viterbi_result.seqstop">seqStop</a> : int,
    <a href="#fld-viterbi_result.modelstart">modelStart</a> : int,
    <a href="#fld-viterbi_result.modelstop">modelStop</a> : int
  }
  type <a href="#type-forward_backward_result">forward_backward_result</a> = {
    <a href="#fld-forward_backward_result.forwardlogoddsbits">forwardLogOddsBits</a> : real,
    <a href="#fld-forward_backward_result.posteriormatchprobs">posteriorMatchProbs</a> : real vector
  }
  val <a href="#val-buildfrommsa">buildFromMsa</a> : {
    <a href="#fld-buildfrommsa.name">name</a> : string,
    <a href="#fld-buildfrommsa.maxgapfrac">maxGapFrac</a> : real,
    <a href="#fld-buildfrommsa.pseudocount">pseudocount</a> : real
  } -&gt; BioMsa.msa -&gt; profile
  val <a href="#val-nameof">nameOf</a> : profile -&gt; string
  val <a href="#val-alphabetof">alphabetOf</a> : profile -&gt; BioSeq.alphabet
  val <a href="#val-modellength">modelLength</a> : profile -&gt; int
  val <a href="#val-parsehmmer3">parseHmmer3</a> : BioLimits.limits -&gt; string -&gt; profile list
  val <a href="#val-formathmmer3">formatHmmer3</a> : profile -&gt; string
  val <a href="#val-viterbi">viterbi</a> : score_mode -&gt; profile * BioSeq.seq -&gt; viterbi_result
  val <a href="#val-forward">forward</a> : score_mode -&gt; profile * BioSeq.seq -&gt; real
  val <a href="#val-forwardbackward">forwardBackward</a> : score_mode -&gt; profile * BioSeq.seq -&gt; forward_backward_result
  val <a href="#val-baumwelch">baumWelch</a> : {
    <a href="#fld-baumwelch.mode">mode</a> : score_mode,
    <a href="#fld-baumwelch.maxiters">maxIters</a> : int,
    <a href="#fld-baumwelch.tol">tol</a> : real
  } -&gt; profile * BioSeq.seq list -&gt; {profile : profile, logLikelihood : real, iterations : int}
end
</pre>

## Types

### <a name="type-profile"></a>`profile`

```sml
type profile
```

Immutable HMMER3 Plan-7 profile HMM with Match (`M`), Insert (`I`), and Delete (`D`) nodes.

### <a name="type-state"></a>`state`

```sml
datatype state =
    StateMatch of int
  | StateInsert of int
  | StateDelete of int
  | StateFlankN
  | StateFlankC
  | StateFlankJ
```

Single state along a Viterbi or posterior-decoded path.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-statematch"></a>`StateMatch` | `int` | 1-based profile node `k` emitting a sequence residue. |
| <a name="con-stateinsert"></a>`StateInsert` | `int` | 1-based profile node `k` emitting an inserted residue. |
| <a name="con-statedelete"></a>`StateDelete` | `int` | 1-based profile node `k` silent deletion. |
| <a name="con-stateflankn"></a>`StateFlankN` |  | N-terminal unaligned flanking state. |
| <a name="con-stateflankc"></a>`StateFlankC` |  | C-terminal unaligned flanking state. |
| <a name="con-stateflankj"></a>`StateFlankJ` |  | Multi-hit joining state between domains. |

### <a name="type-score_mode"></a>`score_mode`

```sml
datatype score_mode =
    LocalUniHit
  | LocalMultiHit
  | GlocalUniHit
```

Alignment mode for Plan-7 scoring.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-localunihit"></a>`LocalUniHit` |  | Local single-domain alignment (HMMER3 default). |
| <a name="con-localmultihit"></a>`LocalMultiHit` |  | Local multi-domain alignment allowing `J` loops. |
| <a name="con-glocalunihit"></a>`GlocalUniHit` |  | Full-model glocal single-domain alignment. |

### <a name="type-viterbi_result"></a>`viterbi_result`

```sml
type viterbi_result = {
  logOddsBits : real,
  path : state vector,
  seqStart : int,
  seqStop : int,
  modelStart : int,
  modelStop : int
}
```

Viterbi decoding result with bit-score and aligned path.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-viterbi_result.logoddsbits"></a>`logOddsBits` | `real` |  |
| <a name="fld-viterbi_result.path"></a>`path` | `state vector` |  |
| <a name="fld-viterbi_result.seqstart"></a>`seqStart` | `int` |  |
| <a name="fld-viterbi_result.seqstop"></a>`seqStop` | `int` |  |
| <a name="fld-viterbi_result.modelstart"></a>`modelStart` | `int` |  |
| <a name="fld-viterbi_result.modelstop"></a>`modelStop` | `int` |  |

### <a name="type-forward_backward_result"></a>`forward_backward_result`

```sml
type forward_backward_result = {
  forwardLogOddsBits : real,
  posteriorMatchProbs : real vector
}
```

Forward-Backward posterior decoding summary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-forward_backward_result.forwardlogoddsbits"></a>`forwardLogOddsBits` | `real` |  |
| <a name="fld-forward_backward_result.posteriormatchprobs"></a>`posteriorMatchProbs` | `real vector` | Per-sequence-position posterior probability of being in any `Match` state. |

## Construction &amp; HMMER3 .hmm Codec

### <a name="val-buildfrommsa"></a>`buildFromMsa`

```sml
val buildFromMsa : {
  name : string,
  maxGapFrac : real,
  pseudocount : real
} -> BioMsa.msa -> profile
```

`buildFromMsa {name, maxGapFrac, pseudocount} m` constructs a Plan-7 profile HMM from `m`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if no match columns survive `maxGapFrac`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildfrommsa.name"></a>`name` | `string` |  |
| <a name="fld-buildfrommsa.maxgapfrac"></a>`maxGapFrac` | `real` |  |
| <a name="fld-buildfrommsa.pseudocount"></a>`pseudocount` | `real` |  |

### <a name="val-nameof"></a>`nameOf`

```sml
val nameOf : profile -> string
```

`nameOf p` returns the profile name of `p`.

### <a name="val-alphabetof"></a>`alphabetOf`

```sml
val alphabetOf : profile -> BioSeq.alphabet
```

`alphabetOf p` returns the sequence alphabet (`Dna`, `Rna`, or `Protein`) of `p`.

### <a name="val-modellength"></a>`modelLength`

```sml
val modelLength : profile -> int
```

`modelLength p` returns the number of match nodes `M` in `p`.

### <a name="val-parsehmmer3"></a>`parseHmmer3`

```sml
val parseHmmer3 : BioLimits.limits -> string -> profile list
```

`parseHmmer3 lim text` parses one or more HMMER3/f `.hmm` profiles from `text`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Format` or `LimitExceeded`.

### <a name="val-formathmmer3"></a>`formatHmmer3`

```sml
val formatHmmer3 : profile -> string
```

`formatHmmer3 p` serializes `p` into valid HMMER3/f `.hmm` text format.

## Scoring, Decoding &amp; Baum-Welch

### <a name="val-viterbi"></a>`viterbi`

```sml
val viterbi : score_mode -> profile * BioSeq.seq -> viterbi_result
```

`viterbi mode (p, seq)` finds the optimal Plan-7 state path and log-odds bit-score of `seq` against `p`.

### <a name="val-forward"></a>`forward`

```sml
val forward : score_mode -> profile * BioSeq.seq -> real
```

`forward mode (p, seq)` computes the full Forward log-odds bit-score summing over all valid paths in log-space.

### <a name="val-forwardbackward"></a>`forwardBackward`

```sml
val forwardBackward : score_mode -> profile * BioSeq.seq -> forward_backward_result
```

`forwardBackward mode (p, seq)` computes the Forward log-odds score and per-position posterior match probabilities.

### <a name="val-baumwelch"></a>`baumWelch`

```sml
val baumWelch : {
  mode : score_mode,
  maxIters : int,
  tol : real
} -> profile * BioSeq.seq list -> {profile : profile, logLikelihood : real, iterations : int}
```

`baumWelch {mode, maxIters, tol} (p, seqs)` refines emission and transition probabilities of `p` via EM on `seqs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-baumwelch.mode"></a>`mode` | `score_mode` |  |
| <a name="fld-baumwelch.maxiters"></a>`maxIters` | `int` |  |
| <a name="fld-baumwelch.tol"></a>`tol` | `real` |  |

---

<sub>Generated by runedoc from lib/bio/bio\_hmm\_sig.sml; do not edit.</sub>
