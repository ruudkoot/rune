# signature BIO_PRETTY

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_PRETTY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_pretty\_sig.sml](../../../../lib/bio/io/bio_pretty_sig.sml) |

## Synopsis

```sml
signature BIO_PRETTY
structure BioPretty :> BIO_PRETTY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioPretty`](../str/BioPretty.md) |  | [lib/bio/io/bio\_pretty.sml](../../../../lib/bio/io/bio_pretty.sml) |

Demand-loaded human-readable `lib/pretty` layout and structured `lib/json`
export formatters for `lib/bio` sequences, alignments, MSAs, SAM/BAM
`flagstat`/`idxstats`, VCF/GFF/BED summaries, ASCII cladograms, and
population-genetics reports.

## Contents

[Types](#types) &middot;
[Pretty.doc Formatters](#prettydoc-formatters) &middot;
[JSON Export Bridges](#json-export-bridges)

## Interface

<pre>
signature BIO_PRETTY =
sig
  datatype <a href="#type-role">role</a> =
      <a href="#con-headerrole">HeaderRole</a>
    | <a href="#con-idrole">IdRole</a>
    | <a href="#con-basearole">BaseARole</a>
    | <a href="#con-basecrole">BaseCRole</a>
    | <a href="#con-basegrole">BaseGRole</a>
    | <a href="#con-basetrole">BaseTRole</a>
    | <a href="#con-ambigrole">AmbigRole</a>
    | <a href="#con-gaprole">GapRole</a>
    | <a href="#con-matchrole">MatchRole</a>
    | <a href="#con-mismatchrole">MismatchRole</a>
    | <a href="#con-coordrole">CoordRole</a>
    | <a href="#con-metricrole">MetricRole</a>
    | <a href="#con-branchrole">BranchRole</a>
  val <a href="#val-alignmentdoc">alignmentDoc</a> : {
    <a href="#fld-alignmentdoc.linewidth">lineWidth</a> : int,
    <a href="#fld-alignmentdoc.queryname">queryName</a> : string,
    <a href="#fld-alignmentdoc.targetname">targetName</a> : string
  } -&gt; BioSeq.seq * BioSeq.seq * BioAlign.alignment -&gt; role Pretty.doc
  val <a href="#val-msadoc">msaDoc</a> : {<a href="#fld-msadoc.blockwidth">blockWidth</a> : int} -&gt; BioMsa.msa -&gt; role Pretty.doc
  val <a href="#val-flagstatdoc">flagstatDoc</a> : BioBam.flagstat -&gt; role Pretty.doc
  val <a href="#val-idxstatsdoc">idxstatsDoc</a> : BioBam.idxstats_row list -&gt; role Pretty.doc
  val <a href="#val-fastqqcdoc">fastqQcDoc</a> : BioFastq.qc_summary -&gt; role Pretty.doc
  val <a href="#val-cladogramdoc">cladogramDoc</a> : {
    <a href="#fld-cladogramdoc.maxwidth">maxWidth</a> : int,
    <a href="#fld-cladogramdoc.showsupport">showSupport</a> : bool,
    <a href="#fld-cladogramdoc.showlengths">showLengths</a> : bool
  } -&gt; BioPhylo.tree -&gt; role Pretty.doc
  val <a href="#val-diversitydoc">diversityDoc</a> : BioPopGen.diversity_stats list -&gt; role Pretty.doc
  val <a href="#val-flagstattojson">flagstatToJson</a> : BioBam.flagstat -&gt; Json.value
  val <a href="#val-fastqqctojson">fastqQcToJson</a> : BioFastq.qc_summary -&gt; Json.value
  val <a href="#val-vcfrecordtojson">vcfRecordToJson</a> : BioVcf.record -&gt; Json.value
  val <a href="#val-phylotojson">phyloToJson</a> : BioPhylo.tree -&gt; Json.value
  val <a href="#val-gwashittojson">gwasHitToJson</a> : BioPopGen.gwas_hit -&gt; Json.value
end
</pre>

## Types

### <a name="type-role"></a>`role`

```sml
datatype role =
    HeaderRole
  | IdRole
  | BaseARole
  | BaseCRole
  | BaseGRole
  | BaseTRole
  | AmbigRole
  | GapRole
  | MatchRole
  | MismatchRole
  | CoordRole
  | MetricRole
  | BranchRole
```

Semantic syntax roles attached to [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) output for terminal/HTML styling.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-headerrole"></a>`HeaderRole` |  |  |
| <a name="con-idrole"></a>`IdRole` |  |  |
| <a name="con-basearole"></a>`BaseARole` |  |  |
| <a name="con-basecrole"></a>`BaseCRole` |  |  |
| <a name="con-basegrole"></a>`BaseGRole` |  |  |
| <a name="con-basetrole"></a>`BaseTRole` |  |  |
| <a name="con-ambigrole"></a>`AmbigRole` |  |  |
| <a name="con-gaprole"></a>`GapRole` |  |  |
| <a name="con-matchrole"></a>`MatchRole` |  |  |
| <a name="con-mismatchrole"></a>`MismatchRole` |  |  |
| <a name="con-coordrole"></a>`CoordRole` |  |  |
| <a name="con-metricrole"></a>`MetricRole` |  |  |
| <a name="con-branchrole"></a>`BranchRole` |  |  |

## Pretty.doc Formatters

### <a name="val-alignmentdoc"></a>`alignmentDoc`

```sml
val alignmentDoc : {
  lineWidth : int,
  queryName : string,
  targetName : string
} -> BioSeq.seq * BioSeq.seq * BioAlign.alignment -> role Pretty.doc
```

`alignmentDoc {lineWidth, queryName, targetName} (q, t, aln)` formats a BLAST-style wrapped pairwise alignment with coordinates and midline.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-alignmentdoc.linewidth"></a>`lineWidth` | `int` |  |
| <a name="fld-alignmentdoc.queryname"></a>`queryName` | `string` |  |
| <a name="fld-alignmentdoc.targetname"></a>`targetName` | `string` |  |

### <a name="val-msadoc"></a>`msaDoc`

```sml
val msaDoc : {blockWidth : int} -> BioMsa.msa -> role Pretty.doc
```

`msaDoc {blockWidth} m` formats `m` as interleaved Clustal-style blocks with consensus line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-msadoc.blockwidth"></a>`blockWidth` | `int` |  |

### <a name="val-flagstatdoc"></a>`flagstatDoc`

```sml
val flagstatDoc : BioBam.flagstat -> role Pretty.doc
```

`flagstatDoc fs` formats `fs` in `samtools flagstat` tabular layout.

### <a name="val-idxstatsdoc"></a>`idxstatsDoc`

```sml
val idxstatsDoc : BioBam.idxstats_row list -> role Pretty.doc
```

`idxstatsDoc rows` formats `rows` in `samtools idxstats` tabular layout.

### <a name="val-fastqqcdoc"></a>`fastqQcDoc`

```sml
val fastqQcDoc : BioFastq.qc_summary -> role Pretty.doc
```

`fastqQcDoc qc` formats a FASTQ QC summary report.

### <a name="val-cladogramdoc"></a>`cladogramDoc`

```sml
val cladogramDoc : {
  maxWidth : int,
  showSupport : bool,
  showLengths : bool
} -> BioPhylo.tree -> role Pretty.doc
```

`cladogramDoc {maxWidth, showSupport, showLengths} t` renders `t` as a clean ASCII rectangular cladogram/phylogram.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cladogramdoc.maxwidth"></a>`maxWidth` | `int` |  |
| <a name="fld-cladogramdoc.showsupport"></a>`showSupport` | `bool` |  |
| <a name="fld-cladogramdoc.showlengths"></a>`showLengths` | `bool` |  |

### <a name="val-diversitydoc"></a>`diversityDoc`

```sml
val diversityDoc : BioPopGen.diversity_stats list -> role Pretty.doc
```

`diversityDoc stats` formats a population-genetics diversity and Tajima's D summary table.

## JSON Export Bridges

### <a name="val-flagstattojson"></a>`flagstatToJson`

```sml
val flagstatToJson : BioBam.flagstat -> Json.value
```

`flagstatToJson fs` encodes `fs` as a structured [`Json.value`](../../json/sig/JSON.md#type-value).

### <a name="val-fastqqctojson"></a>`fastqQcToJson`

```sml
val fastqQcToJson : BioFastq.qc_summary -> Json.value
```

`fastqQcToJson qc` encodes `qc` as a structured [`Json.value`](../../json/sig/JSON.md#type-value).

### <a name="val-vcfrecordtojson"></a>`vcfRecordToJson`

```sml
val vcfRecordToJson : BioVcf.record -> Json.value
```

`vcfRecordToJson item` encodes a VCF/BCF variant record as a [`Json.value`](../../json/sig/JSON.md#type-value).

### <a name="val-phylotojson"></a>`phyloToJson`

```sml
val phyloToJson : BioPhylo.tree -> Json.value
```

`phyloToJson t` encodes a phylogenetic tree (nodes, branch lengths, support, metadata) as a [`Json.value`](../../json/sig/JSON.md#type-value).

### <a name="val-gwashittojson"></a>`gwasHitToJson`

```sml
val gwasHitToJson : BioPopGen.gwas_hit -> Json.value
```

`gwasHitToJson hit` encodes a GWAS association hit as a [`Json.value`](../../json/sig/JSON.md#type-value).

---

<sub>Generated by runedoc from lib/bio/io/bio\_pretty\_sig.sml; do not edit.</sub>
