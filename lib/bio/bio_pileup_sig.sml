(* Streaming alignment pileup engine over coordinate-sorted `BioSam`, `BioBam`,
   and `BioCram` streams: per-locus base/quality/strand/indel columns, depth
   histograms, consensus calling, and diploid Phred-scaled genotype likelihoods
   (`GL`/`PL`) bridging directly to `BioVcf`.

   Area: Science and engineering *)
signature BIO_PILEUP =
sig
  (* ---- Types ---- *)

  (* One aligned read observation at a genomic locus. *)
  type base_call = {
    base : char option,          (* `NONE` if spanned by a reference deletion (`*`). *)
    qual : int,                  (* Phred base quality (`0..93`). *)
    mapq : int,                  (* Read mapping quality (`0..254`). *)
    strand : BioCoord.strand,
    isReadStart : bool,
    isReadEnd : bool,
    indelAfter : string option   (* `SOME "+AC"` for insertion or `SOME "-TT"` for deletion immediately after this base. *)
  }

  (* Complete pileup column at a single reference locus. *)
  type column = {
    refId : int,
    chrom : string,
    pos : BioCoord.pos,
    refBase : char option,
    depth : int,
    calls : base_call vector
  }

  (* Filtering and cap configuration for streaming pileup. *)
  type config = {
    minMapq : int,
    minBaseQual : int,
    excludeFlags : Word16.word,  (* Default: unmapped | secondary | qcFail | duplicate. *)
    maxDepth : int,              (* Cap active reads buffered per locus to keep memory O(maxDepth). *)
    skipZeroDepth : bool,
    reference : BioFasta.indexed option
  }

  (* Per-base diploid genotype likelihoods and consensus call at one pileup locus. *)
  type locus_call = {
    chrom : string,
    pos : BioCoord.pos,
    refBase : char,
    altBases : char list,
    depth : int,
    consensusBase : char,
    phredLikelihoods : int list, (* Phred-scaled `PL` normalized so minimum is `0`. *)
    qualPhred : real
  }

  (* Depth and breadth-of-coverage summary across a target region or genome. *)
  type depth_summary = {
    region : BioCoord.region,
    coveredBases : Int64.int,
    totalBases : Int64.int,
    meanDepth : real,
    medianDepth : real,
    maxDepth : int,
    fractionAtLeast : (int * real) list (* E.g., `[(1, 0.99), (10, 0.95), (30, 0.80)]`. *)
  }

  (* Mutable O(maxDepth)-memory streaming pileup cursor over any coordinate-sorted record stream. *)
  type engine

  (* ---- Default Config & Streaming Pileup ---- *)

  (* Default pileup config (`minMapq = 0`, `minBaseQual = 13`, `maxDepth = 8000`, `skipZeroDepth = true`). *)
  val defaultConfig : config

  (* `openEngine cfg {header, nextRecord}` creates a streaming pileup cursor over any coordinate-sorted alignment source. *)
  val openEngine : config -> {
    header : BioSam.header,
    nextRecord : unit -> BioSam.record option
  } -> engine

  (* `nextColumn eng` advances and returns the next pileup `column`, or `NONE` at EOF.

     Raises: `BioError.BioError` with `Format` if input records are not coordinate-sorted. *)
  val nextColumn : engine -> column option

  (* `callLocus {priorHet} col` computes exact diploid error-model genotype likelihoods (`PL`) and consensus call for `col`. *)
  val callLocus : {priorHet : real} -> column -> locus_call

  (* `locusCallToVcf (hdr, sampleName, call)` converts a non-reference `locus_call` into a `BioVcf.record`. *)
  val locusCallToVcf : BioVcf.header * string * locus_call -> BioVcf.record

  (* `summarizeDepth {thresholds} (eng, region)` streams `eng` over `region` in bounded memory to compute `depth_summary`. *)
  val summarizeDepth : {thresholds : int list} -> engine * BioCoord.region -> depth_summary
end
