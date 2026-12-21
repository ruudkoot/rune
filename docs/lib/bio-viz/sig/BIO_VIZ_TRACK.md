# signature BIO_VIZ_TRACK

[Bio Visualization](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_VIZ_TRACK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/bio/viz/bio\_viz\_track\_sig.sml](../../../../lib/bio/viz/bio_viz_track_sig.sml) |

## Synopsis

```sml
signature BIO_VIZ_TRACK
structure BioVizTrack :> BIO_VIZ_TRACK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioVizTrack`](../str/BioVizTrack.md) |  | [lib/bio/viz/bio\_viz\_track.sml](../../../../lib/bio/viz/bio_viz_track.sml) |

Multi-track genome browser figure renderer: genomic coordinate axis ruler,
GFF3/GTF gene/exon/CDS/UTR transcript models with strand arrows, BED
intervals, BigWig/bedGraph/pileup coverage histograms, stacked BAM read
alignments with mismatch/indel markers, and VCF variant lollipops.

## Contents

[Types](#types) &middot;
[Default Config &amp; Renderers](#default-config--renderers)

## Interface

<pre>
signature BIO_VIZ_TRACK =
sig
  datatype <a href="#type-track">track</a> =
      <a href="#con-rulertrack">RulerTrack</a> of {<a href="#fld-rulertrack.label">label</a> : string}
    | <a href="#con-genetrack">GeneTrack</a> of {<a href="#fld-genetrack.label">label</a> : string, <a href="#fld-genetrack.models">models</a> : BioGff.gene_model list, <a href="#fld-genetrack.heightpt">heightPt</a> : real}
    | <a href="#con-bedtrack">BedTrack</a> of {<a href="#fld-bedtrack.label">label</a> : string, <a href="#fld-bedtrack.records">records</a> : BioBed.record list, <a href="#fld-bedtrack.heightpt">heightPt</a> : real}
    | <a href="#con-signaltrack">SignalTrack</a> of {
        <a href="#fld-signaltrack.label">label</a> : string,
        <a href="#fld-signaltrack.intervals">intervals</a> : BioBigWig.wig_interval list,
        <a href="#fld-signaltrack.yrange">yRange</a> : (real * real) option,
        <a href="#fld-signaltrack.fill">fill</a> : Color.t option,
        <a href="#fld-signaltrack.heightpt">heightPt</a> : real
      }
    | <a href="#con-pileuptrack">PileupTrack</a> of {
        <a href="#fld-pileuptrack.label">label</a> : string,
        <a href="#fld-pileuptrack.columns">columns</a> : BioPileup.column list,
        <a href="#fld-pileuptrack.heightpt">heightPt</a> : real
      }
    | <a href="#con-alignmenttrack">AlignmentTrack</a> of {
        <a href="#fld-alignmenttrack.label">label</a> : string,
        <a href="#fld-alignmenttrack.header">header</a> : BioSam.header,
        <a href="#fld-alignmenttrack.records">records</a> : BioSam.record list,
        <a href="#fld-alignmenttrack.reference">reference</a> : BioSeq.seq option,
        <a href="#fld-alignmenttrack.maxrows">maxRows</a> : int,
        <a href="#fld-alignmenttrack.heightpt">heightPt</a> : real
      }
    | <a href="#con-varianttrack">VariantTrack</a> of {
        <a href="#fld-varianttrack.label">label</a> : string,
        <a href="#fld-varianttrack.records">records</a> : BioVcf.record list,
        <a href="#fld-varianttrack.heightpt">heightPt</a> : real
      }
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.window">window</a> : BioCoord.region,
    <a href="#fld-config.widthpt">widthPt</a> : real,
    <a href="#fld-config.title">title</a> : string option,
    <a href="#fld-config.trackgappt">trackGapPt</a> : real,
    <a href="#fld-config.theme">theme</a> : BioVizTheme.theme
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : BioCoord.region -&gt; config
  val <a href="#val-todraw">toDraw</a> : FontBook.t * config * track list -&gt; Draw.scene
  val <a href="#val-topanel">toPanel</a> : config * track list -&gt; VizFigure.panel
  val <a href="#val-tosvg">toSvg</a> : FontBook.t * config * track list -&gt; Svg.document
end
</pre>

## Types

### <a name="type-track"></a>`track`

```sml
datatype track =
    RulerTrack of {label : string}
  | GeneTrack of {label : string, models : BioGff.gene_model list, heightPt : real}
  | BedTrack of {label : string, records : BioBed.record list, heightPt : real}
  | SignalTrack of {
      label : string,
      intervals : BioBigWig.wig_interval list,
      yRange : (real * real) option,
      fill : Color.t option,
      heightPt : real
    }
  | PileupTrack of {
      label : string,
      columns : BioPileup.column list,
      heightPt : real
    }
  | AlignmentTrack of {
      label : string,
      header : BioSam.header,
      records : BioSam.record list,
      reference : BioSeq.seq option,
      maxRows : int,
      heightPt : real
    }
  | VariantTrack of {
      label : string,
      records : BioVcf.record list,
      heightPt : real
    }
```

Single horizontal track aligned to a shared genomic window [`BioCoord.region`](../../bio/sig/BIO_COORD.md#type-region).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rulertrack"></a>`RulerTrack` | `{label : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rulertrack.label"></a>`label` | `string` |  |
| <a name="con-genetrack"></a>`GeneTrack` | `{label : string, models : BioGff.gene_model list, heightPt : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-genetrack.label"></a>`label` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-genetrack.models"></a>`models` | `BioGff.gene_model list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-genetrack.heightpt"></a>`heightPt` | `real` |  |
| <a name="con-bedtrack"></a>`BedTrack` | `{label : string, records : BioBed.record list, heightPt : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bedtrack.label"></a>`label` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bedtrack.records"></a>`records` | `BioBed.record list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bedtrack.heightpt"></a>`heightPt` | `real` |  |
| <a name="con-signaltrack"></a>`SignalTrack` | `{ label : string, intervals : BioBigWig.wig_interval list, yRange : (real * real) option, fill : Color.t option, heightPt : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-signaltrack.label"></a>`label` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-signaltrack.intervals"></a>`intervals` | `BioBigWig.wig_interval list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-signaltrack.yrange"></a>`yRange` | `(real * real) option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-signaltrack.fill"></a>`fill` | `Color.t option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-signaltrack.heightpt"></a>`heightPt` | `real` |  |
| <a name="con-pileuptrack"></a>`PileupTrack` | `{ label : string, columns : BioPileup.column list, heightPt : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pileuptrack.label"></a>`label` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pileuptrack.columns"></a>`columns` | `BioPileup.column list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pileuptrack.heightpt"></a>`heightPt` | `real` |  |
| <a name="con-alignmenttrack"></a>`AlignmentTrack` | `{ label : string, header : BioSam.header, records : BioSam.record list, reference : BioSeq.seq option, maxRows : int, heightPt : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-alignmenttrack.label"></a>`label` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-alignmenttrack.header"></a>`header` | `BioSam.header` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-alignmenttrack.records"></a>`records` | `BioSam.record list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-alignmenttrack.reference"></a>`reference` | `BioSeq.seq option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-alignmenttrack.maxrows"></a>`maxRows` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-alignmenttrack.heightpt"></a>`heightPt` | `real` |  |
| <a name="con-varianttrack"></a>`VariantTrack` | `{ label : string, records : BioVcf.record list, heightPt : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-varianttrack.label"></a>`label` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-varianttrack.records"></a>`records` | `BioVcf.record list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-varianttrack.heightpt"></a>`heightPt` | `real` |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  window : BioCoord.region,
  widthPt : real,
  title : string option,
  trackGapPt : real,
  theme : BioVizTheme.theme
}
```

Multi-track genome browser layout configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.window"></a>`window` | `BioCoord.region` |  |
| <a name="fld-config.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-config.title"></a>`title` | `string option` |  |
| <a name="fld-config.trackgappt"></a>`trackGapPt` | `real` |  |
| <a name="fld-config.theme"></a>`theme` | `BioVizTheme.theme` |  |

## Default Config &amp; Renderers

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : BioCoord.region -> config
```

`defaultConfig window` returns a default 640 pt wide multi-track browser config for `window`.

### <a name="val-todraw"></a>`toDraw`

```sml
val toDraw : FontBook.t * config * track list -> Draw.scene
```

`toDraw (book, cfg, tracks)` renders stacked aligned genome tracks into a [`Draw.scene`](../../draw/sig/DRAW.md#type-scene).

### <a name="val-topanel"></a>`toPanel`

```sml
val toPanel : config * track list -> VizFigure.panel
```

`toPanel (cfg, tracks)` lifts the multi-track genome view into a composable [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel).

### <a name="val-tosvg"></a>`toSvg`

```sml
val toSvg : FontBook.t * config * track list -> Svg.document
```

`toSvg (book, cfg, tracks)` renders the multi-track genome view directly into an [`Svg.document`](../../svg/sig/SVG.md#type-document).

---

<sub>Generated by runedoc from lib/bio/viz/bio\_viz\_track\_sig.sml; do not edit.</sub>
