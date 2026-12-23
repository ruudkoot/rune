# signature BIO_MSA

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_MSA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_msa\_sig.sml](../../../../lib/bio/bio_msa_sig.sml) |

## Synopsis

```sml
signature BIO_MSA
structure BioMsa :> BIO_MSA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioMsa`](../str/BioMsa.md) |  | [lib/bio/bio\_msa.sml](../../../../lib/bio/bio_msa.sml) |

Multiple Sequence Alignment (MSA) data model, interchange codecs (Aligned
FASTA, PHYLIP sequential &amp; interleaved, Stockholm Pfam/HMMER, Clustal),
gap trimming, consensus calling, Shannon entropy / information content, and
pairwise identity matrices.

## Contents

[Types](#types) &middot;
[Construction &amp; Accessors](#construction--accessors) &middot;
[Statistics &amp; Consensus](#statistics--consensus) &middot;
[Interchange Codecs](#interchange-codecs)

## Interface

<pre>
signature BIO_MSA =
sig
  datatype <a href="#type-format">format</a> =
      <a href="#con-alignedfasta">AlignedFasta</a>
    | <a href="#con-phylipsequential">PhylipSequential</a>
    | <a href="#con-phylipinterleaved">PhylipInterleaved</a>
    | <a href="#con-stockholm">Stockholm</a>
    | <a href="#con-clustal">Clustal</a>
  type <a href="#type-row">row</a> = {
    <a href="#fld-row.id">id</a> : string,
    <a href="#fld-row.description">description</a> : string option,
    <a href="#fld-row.aligned">aligned</a> : BioSeq.seq
  }
  type <a href="#type-stockholm_meta">stockholm_meta</a> = {
    <a href="#fld-stockholm_meta.gf">gf</a> : (string * string) list,
    <a href="#fld-stockholm_meta.gc">gc</a> : (string * string) list,
    <a href="#fld-stockholm_meta.gs">gs</a> : (string * string * string) list,
    <a href="#fld-stockholm_meta.gr">gr</a> : (string * string * string) list
  }
  type <a href="#type-msa">msa</a>
  type <a href="#type-column_profile">column_profile</a> = {
    <a href="#fld-column_profile.columnindex">columnIndex</a> : int,
    <a href="#fld-column_profile.counts">counts</a> : (char * int) list,
    <a href="#fld-column_profile.gapfraction">gapFraction</a> : real,
    <a href="#fld-column_profile.shannonentropybits">shannonEntropyBits</a> : real,
    <a href="#fld-column_profile.informationbits">informationBits</a> : real,
    <a href="#fld-column_profile.consensuschar">consensusChar</a> : char
  }
  val <a href="#val-fromrows">fromRows</a> : {
    <a href="#fld-fromrows.alphabet">alphabet</a> : BioSeq.alphabet,
    <a href="#fld-fromrows.rows">rows</a> : row list,
    <a href="#fld-fromrows.meta">meta</a> : stockholm_meta option
  } -&gt; msa
  val <a href="#val-alphabetof">alphabetOf</a> : msa -&gt; BioSeq.alphabet
  val <a href="#val-rowcount">rowCount</a> : msa -&gt; int
  val <a href="#val-columncount">columnCount</a> : msa -&gt; int
  val <a href="#val-rows">rows</a> : msa -&gt; row vector
  val <a href="#val-stockholmmeta">stockholmMeta</a> : msa -&gt; stockholm_meta option
  val <a href="#val-column">column</a> : msa * int -&gt; char vector
  val <a href="#val-slicecolumns">sliceColumns</a> : msa * int * int -&gt; msa
  val <a href="#val-stripgapcolumns">stripGapColumns</a> : {<a href="#fld-stripgapcolumns.maxgapfraction">maxGapFraction</a> : real} -&gt; msa -&gt; msa
  val <a href="#val-columnprofiles">columnProfiles</a> : msa -&gt; column_profile vector
  val <a href="#val-consensus">consensus</a> : {<a href="#fld-consensus.gapthreshold">gapThreshold</a> : real} -&gt; msa -&gt; BioSeq.seq
  val <a href="#val-pairwiseidentitymatrix">pairwiseIdentityMatrix</a> : msa -&gt; LinAlg.mat
  val <a href="#val-parse">parse</a> : {
    <a href="#fld-parse.format">format</a> : format,
    <a href="#fld-parse.alphabet">alphabet</a> : BioSeq.alphabet,
    <a href="#fld-parse.limits">limits</a> : BioLimits.limits
  } -&gt; string -&gt; msa
  val <a href="#val-formatmsa">formatMsa</a> : format -&gt; msa -&gt; string
end
</pre>

## Types

### <a name="type-format"></a>`format`

```sml
datatype format =
    AlignedFasta
  | PhylipSequential
  | PhylipInterleaved
  | Stockholm
  | Clustal
```

Supported MSA serialization formats.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-alignedfasta"></a>`AlignedFasta` |  |  |
| <a name="con-phylipsequential"></a>`PhylipSequential` |  |  |
| <a name="con-phylipinterleaved"></a>`PhylipInterleaved` |  |  |
| <a name="con-stockholm"></a>`Stockholm` |  |  |
| <a name="con-clustal"></a>`Clustal` |  |  |

### <a name="type-row"></a>`row`

```sml
type row = {
  id : string,
  description : string option,
  aligned : BioSeq.seq
}
```

One aligned row in an MSA.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-row.id"></a>`id` | `string` |  |
| <a name="fld-row.description"></a>`description` | `string option` |  |
| <a name="fld-row.aligned"></a>`aligned` | `BioSeq.seq` | Includes gap characters `-` or `.`. |

### <a name="type-stockholm_meta"></a>`stockholm_meta`

```sml
type stockholm_meta = {
  gf : (string * string) list,
  gc : (string * string) list,
  gs : (string * string * string) list,
  gr : (string * string * string) list
}
```

Stockholm per-file (`#=GF`), per-column (`#=GC`), per-sequence (`#=GS`), and per-residue (`#=GR`) annotations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stockholm_meta.gf"></a>`gf` | `(string * string) list` |  |
| <a name="fld-stockholm_meta.gc"></a>`gc` | `(string * string) list` |  |
| <a name="fld-stockholm_meta.gs"></a>`gs` | `(string * string * string) list` |  |
| <a name="fld-stockholm_meta.gr"></a>`gr` | `(string * string * string) list` |  |

### <a name="type-msa"></a>`msa`

```sml
type msa
```

Validated equal-width Multiple Sequence Alignment.

### <a name="type-column_profile"></a>`column_profile`

```sml
type column_profile = {
  columnIndex : int,
  counts : (char * int) list,
  gapFraction : real,
  shannonEntropyBits : real,
  informationBits : real,
  consensusChar : char
}
```

Per-column conservation statistics (used by `BioVizPlot` sequence logos).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-column_profile.columnindex"></a>`columnIndex` | `int` |  |
| <a name="fld-column_profile.counts"></a>`counts` | `(char * int) list` |  |
| <a name="fld-column_profile.gapfraction"></a>`gapFraction` | `real` |  |
| <a name="fld-column_profile.shannonentropybits"></a>`shannonEntropyBits` | `real` |  |
| <a name="fld-column_profile.informationbits"></a>`informationBits` | `real` | `log2(\|A\|) - H(col)` adjusted for small-sample correction. |
| <a name="fld-column_profile.consensuschar"></a>`consensusChar` | `char` |  |

## Construction &amp; Accessors

### <a name="val-fromrows"></a>`fromRows`

```sml
val fromRows : {
  alphabet : BioSeq.alphabet,
  rows : row list,
  meta : stockholm_meta option
} -> msa
```

`fromRows {alphabet, rows, meta}` validates equal row widths and builds an [`msa`](#type-msa).

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Format` or `Alphabet` if rows are empty, have unequal widths, or violate `alphabet`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrows.alphabet"></a>`alphabet` | `BioSeq.alphabet` |  |
| <a name="fld-fromrows.rows"></a>`rows` | `row list` |  |
| <a name="fld-fromrows.meta"></a>`meta` | `stockholm_meta option` |  |

### <a name="val-alphabetof"></a>`alphabetOf`

```sml
val alphabetOf : msa -> BioSeq.alphabet
```

`alphabetOf m` returns the sequence alphabet of `m`.

### <a name="val-rowcount"></a>`rowCount`

```sml
val rowCount : msa -> int
```

`rowCount m` returns the number of aligned sequences in `m`.

### <a name="val-columncount"></a>`columnCount`

```sml
val columnCount : msa -> int
```

`columnCount m` returns the alignment width (number of columns) of `m`.

### <a name="val-rows"></a>`rows`

```sml
val rows : msa -> row vector
```

`rows m` returns all aligned rows of `m`.

### <a name="val-stockholmmeta"></a>`stockholmMeta`

```sml
val stockholmMeta : msa -> stockholm_meta option
```

`stockholmMeta m` returns optional Stockholm annotation metadata carried by `m`.

### <a name="val-column"></a>`column`

```sml
val column : msa * int -> char vector
```

`column (m, colIdx)` returns the vector of characters across all sequences at column `colIdx`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `colIdx` is out of bounds.

### <a name="val-slicecolumns"></a>`sliceColumns`

```sml
val sliceColumns : msa * int * int -> msa
```

`sliceColumns (m, start, len)` extracts a contiguous sub-alignment of width `len`.

### <a name="val-stripgapcolumns"></a>`stripGapColumns`

```sml
val stripGapColumns : {maxGapFraction : real} -> msa -> msa
```

`stripGapColumns {maxGapFraction} m` removes columns whose gap fraction strictly exceeds `maxGapFraction`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stripgapcolumns.maxgapfraction"></a>`maxGapFraction` | `real` |  |

## Statistics &amp; Consensus

### <a name="val-columnprofiles"></a>`columnProfiles`

```sml
val columnProfiles : msa -> column_profile vector
```

`columnProfiles m` computes per-column symbol counts, entropy, information bits, and consensus character.

### <a name="val-consensus"></a>`consensus`

```sml
val consensus : {gapThreshold : real} -> msa -> BioSeq.seq
```

`consensus {gapThreshold} m` builds the majority-rule consensus sequence of `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-consensus.gapthreshold"></a>`gapThreshold` | `real` |  |

### <a name="val-pairwiseidentitymatrix"></a>`pairwiseIdentityMatrix`

```sml
val pairwiseIdentityMatrix : msa -> LinAlg.mat
```

`pairwiseIdentityMatrix m` computes the symmetric `N x N` fraction-identity matrix ignoring double-gap columns.

## Interchange Codecs

### <a name="val-parse"></a>`parse`

```sml
val parse : {
  format : format,
  alphabet : BioSeq.alphabet,
  limits : BioLimits.limits
} -> string -> msa
```

`parse {format, alphabet, limits} text` parses an MSA in `format` from `text`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Format`, `Alphabet`, or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse.format"></a>`format` | `format` |  |
| <a name="fld-parse.alphabet"></a>`alphabet` | `BioSeq.alphabet` |  |
| <a name="fld-parse.limits"></a>`limits` | `BioLimits.limits` |  |

### <a name="val-formatmsa"></a>`formatMsa`

```sml
val formatMsa : format -> msa -> string
```

`formatMsa fmt m` serializes `m` into Aligned FASTA, PHYLIP, Stockholm, or Clustal format.

---

<sub>Generated by runedoc from lib/bio/bio\_msa\_sig.sml; do not edit.</sub>
