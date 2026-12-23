(* Bidirectional columnar DataFrame bridges between `lib/bio` genomic formats
   and Rune's `lib/relation` (`Rel.t`), exposing unboxed `Int64` genomic
   coordinates, typed `RelCol` schemas, relational joins, grouping/rollup,
   and SQLite pushdown over VCF/BCF, GFF3/GTF, BED, SAM/BAM/CRAM, PAF,
   pileup, and population-genetics datasets.

   Area: Science and engineering *)
signature BIO_REL =
sig
  (* ---- Shared Typed Column Witnesses ---- *)

  (* Contig or chromosome name column witness (`"chrom"`). *)
  val colChrom : string RelCol.col

  (* 0-based inclusive start coordinate column witness (`"start"`). *)
  val colStart : Int64.int RelCol.col

  (* 0-based exclusive stop coordinate column witness (`"stop"`). *)
  val colStop : Int64.int RelCol.col

  (* Genomic strand column witness (`"strand"`, values `"+"`, `"-"`, or `"."`). *)
  val colStrand : string RelCol.col

  (* 0-based variant or locus position column witness (`"pos"`). *)
  val colPos : Int64.int RelCol.col

  (* Reference allele column witness (`"ref"`). *)
  val colRef : string RelCol.col

  (* Alternate allele column witness (`"alt"`). *)
  val colAlt : string RelCol.col

  (* Quality score column witness (`"qual"`). *)
  val colQual : real RelCol.col

  (* Feature or record name column witness (`"name"`). *)
  val colName : string RelCol.col

  (* Numeric feature score column witness (`"score"`). *)
  val colScore : real RelCol.col

  (* ---- Format -> Rel.t Conversions ---- *)

  (* `bedToRel recs` converts BED3-12 records into a columnar `Rel.t` (`chrom, start, stop, strand, name, score`). *)
  val bedToRel : BioBed.record list -> Rel.t

  (* `bedGraphToRel recs` converts bedGraph intervals into a `Rel.t` (`chrom, start, stop, value`). *)
  val bedGraphToRel : BioBed.bedgraph_record list -> Rel.t

  (* `gffToRel recs` converts GFF3/GTF records into a `Rel.t` (`chrom, start, stop, strand, source, feature_type, score, phase, id, parent`). *)
  val gffToRel : BioGff.record list -> Rel.t

  (* `vcfToRel recs` converts VCF/BCF variant sites into a `Rel.t` (`chrom, pos, id, ref, alt, qual, filter, kind`). *)
  val vcfToRel : BioVcf.record list -> Rel.t

  (* `vcfGenotypesToRel (hdr, recs)` explodes per-sample VCF genotypes into a tidy long-form `Rel.t` (`chrom, pos, sample, gt, dosage`). *)
  val vcfGenotypesToRel : BioVcf.header * BioVcf.record list -> Rel.t

  (* `samToRel (hdr, recs)` converts SAM/BAM/CRAM alignment records into a `Rel.t` (`qname, flag, chrom, start, stop, strand, mapq, cigar, tlen`). *)
  val samToRel : BioSam.header * BioSam.record list -> Rel.t

  (* `pafToRel recs` converts minimap2 PAF alignments into a `Rel.t` (`query, qstart, qstop, strand, target, tstart, tstop, matches, block_len, mapq, identity`). *)
  val pafToRel : BioPaf.record list -> Rel.t

  (* `pileupToRel cols` converts pileup columns into a `Rel.t` (`chrom, pos, ref_base, depth`). *)
  val pileupToRel : BioPileup.column list -> Rel.t

  (* `popGenDiversityToRel stats` converts sliding-window diversity stats into a `Rel.t` (`chrom, start, stop, sites, pi, pi_per_site, watterson_theta, tajimas_d`). *)
  val popGenDiversityToRel : BioPopGen.diversity_stats list -> Rel.t

  (* `gwasHitsToRel hits` converts GWAS association hits into a `Rel.t` (`chrom, pos, id, beta, se, stat, p_value, neg_log10_p, maf, n_samples`). *)
  val gwasHitsToRel : BioPopGen.gwas_hit list -> Rel.t

  (* ---- Rel.t -> Format Projections ---- *)

  (* `relToBed rel` extracts BED records from a relation containing at least `chrom`, `start`, and `stop` columns.

     Raises: `BioError.BioError` with `Format` or `Coordinate` on missing columns or invalid intervals. *)
  val relToBed : Rel.t -> BioBed.record list

  (* `relToIntervals rel` projects a relation containing `chrom`, `start`, `stop` (and optional `strand`) into `BioCoord.region list`. *)
  val relToIntervals : Rel.t -> BioCoord.region list
end
