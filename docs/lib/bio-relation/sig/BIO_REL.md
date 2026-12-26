# signature BIO_REL

[Bio Relation](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_REL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/bio/relation/bio\_rel\_sig.sml](../../../../lib/bio/relation/bio_rel_sig.sml) |

## Synopsis

```sml
signature BIO_REL
structure BioRel :> BIO_REL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioRel`](../str/BioRel.md) |  | [lib/bio/relation/bio\_rel.sml](../../../../lib/bio/relation/bio_rel.sml) |

Bidirectional columnar DataFrame bridges between `lib/bio` genomic formats
and Rune's `lib/relation` ([`Rel.t`](../../relation/sig/REL.md#type-t)), exposing unboxed [`Int64`](../../basis/str/Int64.md) genomic
coordinates, typed [`RelCol`](../../relation/str/RelCol.md) schemas, relational joins, grouping/rollup,
and SQLite pushdown over VCF/BCF, GFF3/GTF, BED, SAM/BAM/CRAM, PAF,
pileup, and population-genetics datasets.

## Contents

[Shared Typed Column Witnesses](#shared-typed-column-witnesses) &middot;
[Format -\> Rel.t Conversions](#format---relt-conversions) &middot;
[Rel.t -\> Format Projections](#relt---format-projections)

## Interface

<pre>
signature BIO_REL =
sig
  val <a href="#val-colchrom">colChrom</a> : string RelCol.col
  val <a href="#val-colstart">colStart</a> : Int64.int RelCol.col
  val <a href="#val-colstop">colStop</a> : Int64.int RelCol.col
  val <a href="#val-colstrand">colStrand</a> : string RelCol.col
  val <a href="#val-colpos">colPos</a> : Int64.int RelCol.col
  val <a href="#val-colref">colRef</a> : string RelCol.col
  val <a href="#val-colalt">colAlt</a> : string RelCol.col
  val <a href="#val-colqual">colQual</a> : real RelCol.col
  val <a href="#val-colname">colName</a> : string RelCol.col
  val <a href="#val-colscore">colScore</a> : real RelCol.col
  val <a href="#val-bedtorel">bedToRel</a> : BioBed.record list -&gt; Rel.t
  val <a href="#val-bedgraphtorel">bedGraphToRel</a> : BioBed.bedgraph_record list -&gt; Rel.t
  val <a href="#val-gfftorel">gffToRel</a> : BioGff.record list -&gt; Rel.t
  val <a href="#val-vcftorel">vcfToRel</a> : BioVcf.record list -&gt; Rel.t
  val <a href="#val-vcfgenotypestorel">vcfGenotypesToRel</a> : BioVcf.header * BioVcf.record list -&gt; Rel.t
  val <a href="#val-samtorel">samToRel</a> : BioSam.header * BioSam.record list -&gt; Rel.t
  val <a href="#val-paftorel">pafToRel</a> : BioPaf.record list -&gt; Rel.t
  val <a href="#val-pileuptorel">pileupToRel</a> : BioPileup.column list -&gt; Rel.t
  val <a href="#val-popgendiversitytorel">popGenDiversityToRel</a> : BioPopGen.diversity_stats list -&gt; Rel.t
  val <a href="#val-gwashitstorel">gwasHitsToRel</a> : BioPopGen.gwas_hit list -&gt; Rel.t
  val <a href="#val-reltobed">relToBed</a> : Rel.t -&gt; BioBed.record list
  val <a href="#val-reltointervals">relToIntervals</a> : Rel.t -&gt; BioCoord.region list
end
</pre>

## Shared Typed Column Witnesses

### <a name="val-colchrom"></a>`colChrom`

```sml
val colChrom : string RelCol.col
```

Contig or chromosome name column witness (`"chrom"`).

### <a name="val-colstart"></a>`colStart`

```sml
val colStart : Int64.int RelCol.col
```

0-based inclusive start coordinate column witness (`"start"`).

### <a name="val-colstop"></a>`colStop`

```sml
val colStop : Int64.int RelCol.col
```

0-based exclusive stop coordinate column witness (`"stop"`).

### <a name="val-colstrand"></a>`colStrand`

```sml
val colStrand : string RelCol.col
```

Genomic strand column witness (`"strand"`, values `"+"`, `"-"`, or `"."`).

### <a name="val-colpos"></a>`colPos`

```sml
val colPos : Int64.int RelCol.col
```

0-based variant or locus position column witness (`"pos"`).

### <a name="val-colref"></a>`colRef`

```sml
val colRef : string RelCol.col
```

Reference allele column witness (`"ref"`).

### <a name="val-colalt"></a>`colAlt`

```sml
val colAlt : string RelCol.col
```

Alternate allele column witness (`"alt"`).

### <a name="val-colqual"></a>`colQual`

```sml
val colQual : real RelCol.col
```

Quality score column witness (`"qual"`).

### <a name="val-colname"></a>`colName`

```sml
val colName : string RelCol.col
```

Feature or record name column witness (`"name"`).

### <a name="val-colscore"></a>`colScore`

```sml
val colScore : real RelCol.col
```

Numeric feature score column witness (`"score"`).

## Format -\> Rel.t Conversions

### <a name="val-bedtorel"></a>`bedToRel`

```sml
val bedToRel : BioBed.record list -> Rel.t
```

`bedToRel recs` converts BED3-12 records into a columnar [`Rel.t`](../../relation/sig/REL.md#type-t) (`chrom, start, stop, strand, name, score`).

### <a name="val-bedgraphtorel"></a>`bedGraphToRel`

```sml
val bedGraphToRel : BioBed.bedgraph_record list -> Rel.t
```

`bedGraphToRel recs` converts bedGraph intervals into a [`Rel.t`](../../relation/sig/REL.md#type-t) (`chrom, start, stop, value`).

### <a name="val-gfftorel"></a>`gffToRel`

```sml
val gffToRel : BioGff.record list -> Rel.t
```

`gffToRel recs` converts GFF3/GTF records into a [`Rel.t`](../../relation/sig/REL.md#type-t) (`chrom, start, stop, strand, source, feature_type, score, phase, id, parent`).

### <a name="val-vcftorel"></a>`vcfToRel`

```sml
val vcfToRel : BioVcf.record list -> Rel.t
```

`vcfToRel recs` converts VCF/BCF variant sites into a [`Rel.t`](../../relation/sig/REL.md#type-t) (`chrom, pos, id, ref, alt, qual, filter, kind`).

### <a name="val-vcfgenotypestorel"></a>`vcfGenotypesToRel`

```sml
val vcfGenotypesToRel : BioVcf.header * BioVcf.record list -> Rel.t
```

`vcfGenotypesToRel (hdr, recs)` explodes per-sample VCF genotypes into a tidy long-form [`Rel.t`](../../relation/sig/REL.md#type-t) (`chrom, pos, sample, gt, dosage`).

### <a name="val-samtorel"></a>`samToRel`

```sml
val samToRel : BioSam.header * BioSam.record list -> Rel.t
```

`samToRel (hdr, recs)` converts SAM/BAM/CRAM alignment records into a [`Rel.t`](../../relation/sig/REL.md#type-t) (`qname, flag, chrom, start, stop, strand, mapq, cigar, tlen`).

### <a name="val-paftorel"></a>`pafToRel`

```sml
val pafToRel : BioPaf.record list -> Rel.t
```

`pafToRel recs` converts minimap2 PAF alignments into a [`Rel.t`](../../relation/sig/REL.md#type-t) (`query, qstart, qstop, strand, target, tstart, tstop, matches, block_len, mapq, identity`).

### <a name="val-pileuptorel"></a>`pileupToRel`

```sml
val pileupToRel : BioPileup.column list -> Rel.t
```

`pileupToRel cols` converts pileup columns into a [`Rel.t`](../../relation/sig/REL.md#type-t) (`chrom, pos, ref_base, depth`).

### <a name="val-popgendiversitytorel"></a>`popGenDiversityToRel`

```sml
val popGenDiversityToRel : BioPopGen.diversity_stats list -> Rel.t
```

`popGenDiversityToRel stats` converts sliding-window diversity stats into a [`Rel.t`](../../relation/sig/REL.md#type-t) (`chrom, start, stop, sites, pi, pi_per_site, watterson_theta, tajimas_d`).

### <a name="val-gwashitstorel"></a>`gwasHitsToRel`

```sml
val gwasHitsToRel : BioPopGen.gwas_hit list -> Rel.t
```

`gwasHitsToRel hits` converts GWAS association hits into a [`Rel.t`](../../relation/sig/REL.md#type-t) (`chrom, pos, id, beta, se, stat, p_value, neg_log10_p, maf, n_samples`).

## Rel.t -\> Format Projections

### <a name="val-reltobed"></a>`relToBed`

```sml
val relToBed : Rel.t -> BioBed.record list
```

`relToBed rel` extracts BED records from a relation containing at least `chrom`, `start`, and `stop` columns.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` or `Coordinate` on missing columns or invalid intervals.

### <a name="val-reltointervals"></a>`relToIntervals`

```sml
val relToIntervals : Rel.t -> BioCoord.region list
```

`relToIntervals rel` projects a relation containing `chrom`, `start`, `stop` (and optional `strand`) into `BioCoord.region list`.

---

<sub>Generated by runedoc from lib/bio/relation/bio\_rel\_sig.sml; do not edit.</sub>
