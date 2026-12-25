# structure BioVizPlot

[Bio Visualization and Plotting](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **BioVizPlot**

|  |  |
| --- | --- |
| Signature | [`BIO_VIZ_PLOT`](../sig/BIO_VIZ_PLOT.md) |
| Status | required |
| Members | 11 |
| Tests | not listed |
| Source | [lib/bio/plot/bio\_viz\_plot.sml](../../../../lib/bio/plot/bio_viz_plot.sml) |

## Synopsis

```sml
structure BioVizPlot :> BIO_VIZ_PLOT
```

## Members

What each means is on [`BIO_VIZ_PLOT`](../sig/BIO_VIZ_PLOT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`dotplot_config`](../sig/BIO_VIZ_PLOT.md#type-dotplot_config) | `{checkRevComp : bool, heightPt : real, kmerSize : int, theme : {base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, branchStroke : Color.t, cdsFill : Color.t, cladePalette : Color.t vector, exonFill : Color.t, indelStroke : Color.t, intronStroke : Color.t, minusStrandFill : Color.t, mismatchFill : Color.t, nucleotideColor : char -> Color.t, plusStrandFill : Color.t, proteinColor : BioVizTheme.protein_palette -> char -> Color.t, qualColor : int -> Color.t, utrFill : Color.t}, title : string option, widthPt : real, xLabel : string, yLabel : string}` |
| type | [`manhattan_config`](../sig/BIO_VIZ_PLOT.md#type-manhattan_config) | `{annotateTopN : int, genomeWideP : real, heightPt : real, suggestiveP : real, theme : {base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, branchStroke : Color.t, cdsFill : Color.t, cladePalette : Color.t vector, exonFill : Color.t, indelStroke : Color.t, intronStroke : Color.t, minusStrandFill : Color.t, mismatchFill : Color.t, nucleotideColor : char -> Color.t, plusStrandFill : Color.t, proteinColor : BioVizTheme.protein_palette -> char -> Color.t, qualColor : int -> Color.t, utrFill : Color.t}, title : string option, widthPt : real}` |
| type | [`msa_logo_config`](../sig/BIO_VIZ_PLOT.md#type-msa_logo_config) | `{endCol : int option, proteinPalette : BioVizTheme.protein_palette, showConservation : bool, showLogo : bool, startCol : int, theme : {base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, branchStroke : Color.t, cdsFill : Color.t, cladePalette : Color.t vector, exonFill : Color.t, indelStroke : Color.t, intronStroke : Color.t, minusStrandFill : Color.t, mismatchFill : Color.t, nucleotideColor : char -> Color.t, plusStrandFill : Color.t, proteinColor : BioVizTheme.protein_palette -> char -> Color.t, qualColor : int -> Color.t, utrFill : Color.t}, title : string option, widthPt : real}` |
| type | [`volcano_config`](../sig/BIO_VIZ_PLOT.md#type-volcano_config) | `{annotateTopN : int, fcThreshold : real, heightPt : real, pThreshold : real, theme : {base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, branchStroke : Color.t, cdsFill : Color.t, cladePalette : Color.t vector, exonFill : Color.t, indelStroke : Color.t, intronStroke : Color.t, minusStrandFill : Color.t, mismatchFill : Color.t, nucleotideColor : char -> Color.t, plusStrandFill : Color.t, proteinColor : BioVizTheme.protein_palette -> char -> Color.t, qualColor : int -> Color.t, utrFill : Color.t}, title : string option, widthPt : real}` |
| type | [`volcano_point`](../sig/BIO_VIZ_PLOT.md#type-volcano_point) | `{label : string option, log2Fc : real, pValue : real}` |
| val | [`dotplot`](../sig/BIO_VIZ_PLOT.md#val-dotplot) | `dotplot_config * BioSeq.seq * BioSeq.seq -> Plot.plot2d` |
| val | [`gwasQqPlot`](../sig/BIO_VIZ_PLOT.md#val-gwasqqplot) | `{heightPt : real, theme : {base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, branchStroke : Color.t, cdsFill : Color.t, cladePalette : Color.t vector, exonFill : Color.t, indelStroke : Color.t, intronStroke : Color.t, minusStrandFill : Color.t, mismatchFill : Color.t, nucleotideColor : char -> Color.t, plusStrandFill : Color.t, proteinColor : BioVizTheme.protein_palette -> char -> Color.t, qualColor : int -> Color.t, utrFill : Color.t}, title : string option, widthPt : real} -> real vector -> Plot.plot2d` |
| val | [`manhattanPlot`](../sig/BIO_VIZ_PLOT.md#val-manhattanplot) | `manhattan_config * {beta : real, chrom : string, id : string option, maf : real, nSamples : int, negLog10P : real, pValue : real, pos : BioCoord.pos, se : real, stat : real} list -> Plot.plot2d` |
| val | [`msaLogoToDraw`](../sig/BIO_VIZ_PLOT.md#val-msalogotodraw) | `FontBook.t * msa_logo_config * BioMsa.msa -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`msaLogoToPanel`](../sig/BIO_VIZ_PLOT.md#val-msalogotopanel) | `msa_logo_config * BioMsa.msa -> VizFigure.panel` |
| val | [`volcanoPlot`](../sig/BIO_VIZ_PLOT.md#val-volcanoplot) | `volcano_config * volcano_point list -> Plot.plot2d` |

---

<sub>Generated by runedoc from lib/bio/plot/bio\_viz\_plot.sml; do not edit.</sub>
