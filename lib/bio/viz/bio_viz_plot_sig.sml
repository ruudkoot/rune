(* Bioinformatics data visualizations over `lib/plot` and `lib/draw`:
   self/pairwise sequence dotplots, MSA alignment tracks with Shannon
   information sequence logos, Manhattan GWAS plots, differential-expression /
   effect-size Volcano plots, and GWAS Q-Q plots with genomic inflation
   `lambda_GC`.

   Area: Science and engineering *)
signature BIO_VIZ_PLOT =
sig
  (* ---- Types ---- *)

  (* Configuration for a pairwise or self k-mer / alignment dotplot. *)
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

  (* Configuration for an MSA alignment track and Shannon sequence logo figure. *)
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

  (* Configuration for a chromosome-colored GWAS Manhattan plot. *)
  type manhattan_config = {
    title : string option,
    genomeWideP : real,       (* Typically `5.0e~8`. *)
    suggestiveP : real,       (* Typically `1.0e~5`. *)
    annotateTopN : int,
    widthPt : real,
    heightPt : real,
    theme : BioVizTheme.theme
  }

  (* Point input for a Volcano plot (`log2FoldChange` vs `pValue`). *)
  type volcano_point = {
    label : string option,
    log2Fc : real,
    pValue : real
  }

  (* Configuration for a Volcano plot. *)
  type volcano_config = {
    title : string option,
    fcThreshold : real,
    pThreshold : real,
    annotateTopN : int,
    widthPt : real,
    heightPt : real,
    theme : BioVizTheme.theme
  }

  (* ---- Plot & Scene Builders ---- *)

  (* `dotplot (cfg, seqX, seqY)` builds a `Plot.plot2d` pairwise/self k-mer dotplot highlighting forward and reverse-complement diagonals. *)
  val dotplot : dotplot_config * BioSeq.seq * BioSeq.seq -> Plot.plot2d

  (* `msaLogoToDraw (book, cfg, m)` renders an MSA block with optional Shannon information-bits sequence logo into a `Draw.scene`. *)
  val msaLogoToDraw : FontBook.t * msa_logo_config * BioMsa.msa -> Draw.scene

  (* `msaLogoToPanel (cfg, m)` lifts the MSA + sequence logo figure into a `VizFigure.panel`. *)
  val msaLogoToPanel : msa_logo_config * BioMsa.msa -> VizFigure.panel

  (* `manhattanPlot (cfg, hits)` builds a `Plot.plot2d` GWAS Manhattan plot with alternating chromosome colors and significance thresholds. *)
  val manhattanPlot : manhattan_config * BioPopGen.gwas_hit list -> Plot.plot2d

  (* `volcanoPlot (cfg, pts)` builds a `Plot.plot2d` Volcano plot highlighting significantly up- and down-regulated points. *)
  val volcanoPlot : volcano_config * volcano_point list -> Plot.plot2d

  (* `gwasQqPlot {title, widthPt, heightPt, theme} pValues` builds a `Plot.plot2d` observed-vs-expected `-log10(p)` Q-Q plot annotated with `lambda_GC`. *)
  val gwasQqPlot : {
    title : string option,
    widthPt : real,
    heightPt : real,
    theme : BioVizTheme.theme
  } -> real vector -> Plot.plot2d
end
