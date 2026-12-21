# signature BIO_VIZ_PLOT

[Bio Visualization](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_VIZ_PLOT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/bio/viz/bio\_viz\_plot\_sig.sml](../../../../lib/bio/viz/bio_viz_plot_sig.sml) |

## Synopsis

```sml
signature BIO_VIZ_PLOT
structure BioVizPlot :> BIO_VIZ_PLOT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioVizPlot`](../str/BioVizPlot.md) |  | [lib/bio/viz/bio\_viz\_plot.sml](../../../../lib/bio/viz/bio_viz_plot.sml) |

Bioinformatics data visualizations over `lib/plot` and `lib/draw`:
self/pairwise sequence dotplots, MSA alignment tracks with Shannon
information sequence logos, Manhattan GWAS plots, differential-expression /
effect-size Volcano plots, and GWAS Q-Q plots with genomic inflation
`lambda_GC`.

## Contents

[Types](#types) &middot;
[Plot &amp; Scene Builders](#plot--scene-builders)

## Interface

<pre>
signature BIO_VIZ_PLOT =
sig
  type <a href="#type-dotplot_config">dotplot_config</a> = {
    <a href="#fld-dotplot_config.title">title</a> : string option,
    <a href="#fld-dotplot_config.xlabel">xLabel</a> : string,
    <a href="#fld-dotplot_config.ylabel">yLabel</a> : string,
    <a href="#fld-dotplot_config.kmersize">kmerSize</a> : int,
    <a href="#fld-dotplot_config.checkrevcomp">checkRevComp</a> : bool,
    <a href="#fld-dotplot_config.widthpt">widthPt</a> : real,
    <a href="#fld-dotplot_config.heightpt">heightPt</a> : real,
    <a href="#fld-dotplot_config.theme">theme</a> : BioVizTheme.theme
  }
  type <a href="#type-msa_logo_config">msa_logo_config</a> = {
    <a href="#fld-msa_logo_config.title">title</a> : string option,
    <a href="#fld-msa_logo_config.startcol">startCol</a> : int,
    <a href="#fld-msa_logo_config.endcol">endCol</a> : int option,
    <a href="#fld-msa_logo_config.showlogo">showLogo</a> : bool,
    <a href="#fld-msa_logo_config.showconservation">showConservation</a> : bool,
    <a href="#fld-msa_logo_config.proteinpalette">proteinPalette</a> : BioVizTheme.protein_palette,
    <a href="#fld-msa_logo_config.widthpt">widthPt</a> : real,
    <a href="#fld-msa_logo_config.theme">theme</a> : BioVizTheme.theme
  }
  type <a href="#type-manhattan_config">manhattan_config</a> = {
    <a href="#fld-manhattan_config.title">title</a> : string option,
    <a href="#fld-manhattan_config.genomewidep">genomeWideP</a> : real,
    <a href="#fld-manhattan_config.suggestivep">suggestiveP</a> : real,
    <a href="#fld-manhattan_config.annotatetopn">annotateTopN</a> : int,
    <a href="#fld-manhattan_config.widthpt">widthPt</a> : real,
    <a href="#fld-manhattan_config.heightpt">heightPt</a> : real,
    <a href="#fld-manhattan_config.theme">theme</a> : BioVizTheme.theme
  }
  type <a href="#type-volcano_point">volcano_point</a> = {
    <a href="#fld-volcano_point.label">label</a> : string option,
    <a href="#fld-volcano_point.log2fc">log2Fc</a> : real,
    <a href="#fld-volcano_point.pvalue">pValue</a> : real
  }
  type <a href="#type-volcano_config">volcano_config</a> = {
    <a href="#fld-volcano_config.title">title</a> : string option,
    <a href="#fld-volcano_config.fcthreshold">fcThreshold</a> : real,
    <a href="#fld-volcano_config.pthreshold">pThreshold</a> : real,
    <a href="#fld-volcano_config.annotatetopn">annotateTopN</a> : int,
    <a href="#fld-volcano_config.widthpt">widthPt</a> : real,
    <a href="#fld-volcano_config.heightpt">heightPt</a> : real,
    <a href="#fld-volcano_config.theme">theme</a> : BioVizTheme.theme
  }
  val <a href="#val-dotplot">dotplot</a> : dotplot_config * BioSeq.seq * BioSeq.seq -&gt; Plot.plot2d
  val <a href="#val-msalogotodraw">msaLogoToDraw</a> : FontBook.t * msa_logo_config * BioMsa.msa -&gt; Draw.scene
  val <a href="#val-msalogotopanel">msaLogoToPanel</a> : msa_logo_config * BioMsa.msa -&gt; VizFigure.panel
  val <a href="#val-manhattanplot">manhattanPlot</a> : manhattan_config * BioPopGen.gwas_hit list -&gt; Plot.plot2d
  val <a href="#val-volcanoplot">volcanoPlot</a> : volcano_config * volcano_point list -&gt; Plot.plot2d
  val <a href="#val-gwasqqplot">gwasQqPlot</a> : {
    <a href="#fld-gwasqqplot.title">title</a> : string option,
    <a href="#fld-gwasqqplot.widthpt">widthPt</a> : real,
    <a href="#fld-gwasqqplot.heightpt">heightPt</a> : real,
    <a href="#fld-gwasqqplot.theme">theme</a> : BioVizTheme.theme
  } -&gt; real vector -&gt; Plot.plot2d
end
</pre>

## Types

### <a name="type-dotplot_config"></a>`dotplot_config`

```sml
type dotplot_config = {
  title : string option,
  xLabel : string,
  yLabel : string,
  kmerSize : int,
  checkRevComp : bool,
  widthPt : real,
  heightPt : real,
  theme : BioVizTheme.theme
}
```

Configuration for a pairwise or self k-mer / alignment dotplot.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dotplot_config.title"></a>`title` | `string option` |  |
| <a name="fld-dotplot_config.xlabel"></a>`xLabel` | `string` |  |
| <a name="fld-dotplot_config.ylabel"></a>`yLabel` | `string` |  |
| <a name="fld-dotplot_config.kmersize"></a>`kmerSize` | `int` |  |
| <a name="fld-dotplot_config.checkrevcomp"></a>`checkRevComp` | `bool` |  |
| <a name="fld-dotplot_config.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-dotplot_config.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-dotplot_config.theme"></a>`theme` | `BioVizTheme.theme` |  |

### <a name="type-msa_logo_config"></a>`msa_logo_config`

```sml
type msa_logo_config = {
  title : string option,
  startCol : int,
  endCol : int option,
  showLogo : bool,
  showConservation : bool,
  proteinPalette : BioVizTheme.protein_palette,
  widthPt : real,
  theme : BioVizTheme.theme
}
```

Configuration for an MSA alignment track and Shannon sequence logo figure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-msa_logo_config.title"></a>`title` | `string option` |  |
| <a name="fld-msa_logo_config.startcol"></a>`startCol` | `int` |  |
| <a name="fld-msa_logo_config.endcol"></a>`endCol` | `int option` |  |
| <a name="fld-msa_logo_config.showlogo"></a>`showLogo` | `bool` |  |
| <a name="fld-msa_logo_config.showconservation"></a>`showConservation` | `bool` |  |
| <a name="fld-msa_logo_config.proteinpalette"></a>`proteinPalette` | `BioVizTheme.protein_palette` |  |
| <a name="fld-msa_logo_config.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-msa_logo_config.theme"></a>`theme` | `BioVizTheme.theme` |  |

### <a name="type-manhattan_config"></a>`manhattan_config`

```sml
type manhattan_config = {
  title : string option,
  genomeWideP : real,
  suggestiveP : real,
  annotateTopN : int,
  widthPt : real,
  heightPt : real,
  theme : BioVizTheme.theme
}
```

Configuration for a chromosome-colored GWAS Manhattan plot.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-manhattan_config.title"></a>`title` | `string option` |  |
| <a name="fld-manhattan_config.genomewidep"></a>`genomeWideP` | `real` | Typically `5.0e~8`. |
| <a name="fld-manhattan_config.suggestivep"></a>`suggestiveP` | `real` | Typically `1.0e~5`. |
| <a name="fld-manhattan_config.annotatetopn"></a>`annotateTopN` | `int` |  |
| <a name="fld-manhattan_config.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-manhattan_config.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-manhattan_config.theme"></a>`theme` | `BioVizTheme.theme` |  |

### <a name="type-volcano_point"></a>`volcano_point`

```sml
type volcano_point = {
  label : string option,
  log2Fc : real,
  pValue : real
}
```

Point input for a Volcano plot (`log2FoldChange` vs `pValue`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-volcano_point.label"></a>`label` | `string option` |  |
| <a name="fld-volcano_point.log2fc"></a>`log2Fc` | `real` |  |
| <a name="fld-volcano_point.pvalue"></a>`pValue` | `real` |  |

### <a name="type-volcano_config"></a>`volcano_config`

```sml
type volcano_config = {
  title : string option,
  fcThreshold : real,
  pThreshold : real,
  annotateTopN : int,
  widthPt : real,
  heightPt : real,
  theme : BioVizTheme.theme
}
```

Configuration for a Volcano plot.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-volcano_config.title"></a>`title` | `string option` |  |
| <a name="fld-volcano_config.fcthreshold"></a>`fcThreshold` | `real` |  |
| <a name="fld-volcano_config.pthreshold"></a>`pThreshold` | `real` |  |
| <a name="fld-volcano_config.annotatetopn"></a>`annotateTopN` | `int` |  |
| <a name="fld-volcano_config.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-volcano_config.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-volcano_config.theme"></a>`theme` | `BioVizTheme.theme` |  |

## Plot &amp; Scene Builders

### <a name="val-dotplot"></a>`dotplot`

```sml
val dotplot : dotplot_config * BioSeq.seq * BioSeq.seq -> Plot.plot2d
```

`dotplot (cfg, seqX, seqY)` builds a [`Plot.plot2d`](../../plot/sig/PLOT.md#val-plot2d) pairwise/self k-mer dotplot highlighting forward and reverse-complement diagonals.

### <a name="val-msalogotodraw"></a>`msaLogoToDraw`

```sml
val msaLogoToDraw : FontBook.t * msa_logo_config * BioMsa.msa -> Draw.scene
```

`msaLogoToDraw (book, cfg, m)` renders an MSA block with optional Shannon information-bits sequence logo into a [`Draw.scene`](../../draw/sig/DRAW.md#type-scene).

### <a name="val-msalogotopanel"></a>`msaLogoToPanel`

```sml
val msaLogoToPanel : msa_logo_config * BioMsa.msa -> VizFigure.panel
```

`msaLogoToPanel (cfg, m)` lifts the MSA + sequence logo figure into a [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel).

### <a name="val-manhattanplot"></a>`manhattanPlot`

```sml
val manhattanPlot : manhattan_config * BioPopGen.gwas_hit list -> Plot.plot2d
```

`manhattanPlot (cfg, hits)` builds a [`Plot.plot2d`](../../plot/sig/PLOT.md#val-plot2d) GWAS Manhattan plot with alternating chromosome colors and significance thresholds.

### <a name="val-volcanoplot"></a>`volcanoPlot`

```sml
val volcanoPlot : volcano_config * volcano_point list -> Plot.plot2d
```

`volcanoPlot (cfg, pts)` builds a [`Plot.plot2d`](../../plot/sig/PLOT.md#val-plot2d) Volcano plot highlighting significantly up- and down-regulated points.

### <a name="val-gwasqqplot"></a>`gwasQqPlot`

```sml
val gwasQqPlot : {
  title : string option,
  widthPt : real,
  heightPt : real,
  theme : BioVizTheme.theme
} -> real vector -> Plot.plot2d
```

`gwasQqPlot {title, widthPt, heightPt, theme} pValues` builds a [`Plot.plot2d`](../../plot/sig/PLOT.md#val-plot2d) observed-vs-expected `-log10(p)` Q-Q plot annotated with `lambda_GC`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gwasqqplot.title"></a>`title` | `string option` |  |
| <a name="fld-gwasqqplot.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-gwasqqplot.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-gwasqqplot.theme"></a>`theme` | `BioVizTheme.theme` |  |

---

<sub>Generated by runedoc from lib/bio/viz/bio\_viz\_plot\_sig.sml; do not edit.</sub>
