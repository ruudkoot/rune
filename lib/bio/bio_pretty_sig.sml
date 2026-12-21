(* Demand-loaded human-readable `lib/pretty` layout and structured `lib/json`
   export formatters for `lib/bio` sequences, alignments, MSAs, SAM/BAM
   `flagstat`/`idxstats`, VCF/GFF/BED summaries, ASCII cladograms, and
   population-genetics reports.

   Area: Science and engineering *)
signature BIO_PRETTY =
sig
  (* ---- Types ---- *)

  (* Semantic syntax roles attached to `Pretty.doc` output for terminal/HTML styling. *)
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

  (* ---- Pretty.doc Formatters ---- *)

  (* `alignmentDoc {lineWidth, queryName, targetName} (q, t, aln)` formats a BLAST-style wrapped pairwise alignment with coordinates and midline. *)
  val alignmentDoc : {
    lineWidth : int,
    queryName : string,
    targetName : string
  } -> BioSeq.seq * BioSeq.seq * BioAlign.alignment -> role Pretty.doc

  (* `msaDoc {blockWidth} m` formats `m` as interleaved Clustal-style blocks with consensus line. *)
  val msaDoc : {blockWidth : int} -> BioMsa.msa -> role Pretty.doc

  (* `flagstatDoc fs` formats `fs` in `samtools flagstat` tabular layout. *)
  val flagstatDoc : BioBam.flagstat -> role Pretty.doc

  (* `idxstatsDoc rows` formats `rows` in `samtools idxstats` tabular layout. *)
  val idxstatsDoc : BioBam.idxstats_row list -> role Pretty.doc

  (* `fastqQcDoc qc` formats a FASTQ QC summary report. *)
  val fastqQcDoc : BioFastq.qc_summary -> role Pretty.doc

  (* `cladogramDoc {maxWidth, showSupport, showLengths} t` renders `t` as a clean ASCII rectangular cladogram/phylogram. *)
  val cladogramDoc : {
    maxWidth : int,
    showSupport : bool,
    showLengths : bool
  } -> BioPhylo.tree -> role Pretty.doc

  (* `diversityDoc stats` formats a population-genetics diversity and Tajima's D summary table. *)
  val diversityDoc : BioPopGen.diversity_stats list -> role Pretty.doc

  (* ---- JSON Export Bridges ---- *)

  (* `flagstatToJson fs` encodes `fs` as a structured `Json.value`. *)
  val flagstatToJson : BioBam.flagstat -> Json.value

  (* `fastqQcToJson qc` encodes `qc` as a structured `Json.value`. *)
  val fastqQcToJson : BioFastq.qc_summary -> Json.value

  (* `vcfRecordToJson item` encodes a VCF/BCF variant record as a `Json.value`. *)
  val vcfRecordToJson : BioVcf.record -> Json.value

  (* `phyloToJson t` encodes a phylogenetic tree (nodes, branch lengths, support, metadata) as a `Json.value`. *)
  val phyloToJson : BioPhylo.tree -> Json.value

  (* `gwasHitToJson hit` encodes a GWAS association hit as a `Json.value`. *)
  val gwasHitToJson : BioPopGen.gwas_hit -> Json.value
end
