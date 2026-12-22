(* Multi-track genome browser figure renderer: genomic coordinate axis ruler,
   GFF3/GTF gene/exon/CDS/UTR transcript models with strand arrows, BED
   intervals, BigWig/bedGraph/pileup coverage histograms, stacked BAM read
   alignments with mismatch/indel markers, and VCF variant lollipops.

   Area: Science and engineering *)
signature BIO_VIZ_TRACK =
sig
  (* ---- Types ---- *)

  (* Single horizontal track aligned to a shared genomic window `BioCoord.region`. *)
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

  (* Multi-track genome browser layout configuration. *)
  type config = {
    window : BioCoord.region,
    widthPt : real,
    title : string option,
    trackGapPt : real,
    theme : BioVizTheme.theme
  }

  (* ---- Default Config & Renderers ---- *)

  (* `defaultConfig window` returns a default 640 pt wide multi-track browser config for `window`. *)
  val defaultConfig : BioCoord.region -> config

  (* `toDraw (book, cfg, tracks)` renders stacked aligned genome tracks into a `Draw.scene`. *)
  val toDraw : FontBook.t * config * track list -> Draw.scene

  (* `toPanel (cfg, tracks)` lifts the multi-track genome view into a composable `VizFigure.panel`. *)
  val toPanel : config * track list -> VizFigure.panel

  (* `toSvg (book, cfg, tracks)` renders the multi-track genome view directly into an `Svg.document`. *)
  val toSvg : FontBook.t * config * track list -> Svg.document
end
