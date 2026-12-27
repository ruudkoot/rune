(* Streaming alignment pileup engine over coordinate-sorted `BioSam`, `BioBam`,
   and `BioCram` streams: per-locus base/quality/strand/indel columns, depth
   histograms, consensus calling, and diploid Phred-scaled genotype likelihoods
   (`GL`/`PL`) bridging directly to `BioVcf`.

   Area: Science and engineering *)
signature BIO_PILEUP =
sig
  (* ---- Shared Alignment Data Model Types (re-exported by `BioSam`) ---- *)

  (* SAM `@HD SO` sort order tag. *)
  datatype sort_order =
      SortUnknown     (* Sort order unknown or unspecified. *)
    | SortUnsorted    (* Unsorted alignments. *)
    | SortQueryname   (* Sorted by query read name. *)
    | SortCoordinate  (* Sorted by reference sequence ID and 0-based position. *)

  (* SAM `@SQ` reference sequence dictionary entry. *)
  type ref_seq = {
    name : string,
    length : Int64.int,
    md5 : string option,
    uri : string option,
    extra : (string * string) list
  }

  (* SAM `@RG` read group entry. *)
  type read_group = {
    id : string,
    tags : (string * string) list
  }

  (* SAM `@PG` program entry. *)
  type program = {
    id : string,
    tags : (string * string) list
  }

  (* Parsed SAM/BAM/CRAM header shared across `BioPileup`, `BioSam`, `BioBam`, and `BioCram`. *)
  type sam_header = {
    version : string,
    sortOrder : sort_order,
    groupOrder : string option,
    refSeqs : ref_seq vector,
    readGroups : read_group list,
    programs : program list,
    comments : string list
  }

  (* Typed SAMv1 auxiliary tag array (`B:<type>,...`). *)
  datatype aux_array =
      ArrI8 of int vector            (* Signed 8-bit integer array (`c`). *)
    | ArrU8 of Word8Vector.vector    (* Unsigned 8-bit integer array (`C`). *)
    | ArrI16 of int vector           (* Signed 16-bit integer array (`s`). *)
    | ArrU16 of int vector           (* Unsigned 16-bit integer array (`S`). *)
    | ArrI32 of Int32.int vector     (* Signed 32-bit integer array (`i`). *)
    | ArrU32 of Word32.word vector   (* Unsigned 32-bit integer array (`I`). *)
    | ArrF32 of real vector          (* 32-bit floating-point array (`f`). *)

  (* Typed SAMv1 optional auxiliary tag payload (`A`/`i`/`f`/`Z`/`H`/`B`). *)
  datatype aux_value =
      AuxChar of char                (* Single printable character (`A`). *)
    | AuxInt of Int64.int            (* Signed/unsigned integer (`c`/`C`/`s`/`S`/`i`/`I`). *)
    | AuxFloat of real               (* Single-precision float (`f`). *)
    | AuxString of string            (* Printable string (`Z`). *)
    | AuxHex of Word8Vector.vector   (* Hex-encoded byte array (`H`). *)
    | AuxArray of aux_array          (* Typed numeric array (`B`). *)

  (* Single optional auxiliary tag `(twoCharTag, value)`. *)
  type aux_tag = string * aux_value

  (* Canonical HTS alignment record shared by `BioPileup`, `BioSam`, `BioBam`, and `BioCram`. *)
  type sam_record = {
    qname : string,
    flag : Word16.word,
    refId : int option,            (* 0-based index into `#refSeqs header`, or `NONE` if unmapped. *)
    pos : BioCoord.pos option,     (* 0-based leftmost mapping position on reference, or `NONE`. *)
    mapq : int option,             (* Mapping quality `0..254`, or `NONE` for unavailable (`255`). *)
    cigar : BioAlign.cigar_op list,
    mateRefId : int option,
    matePos : BioCoord.pos option,
    tlen : Int64.int,
    seq : BioSeq.seq option,       (* `NONE` for SAM `*`. *)
    qual : BioSeq.qual option,     (* `NONE` for SAM `*`. *)
    aux : aux_tag list
  }

  (* Reference sequence provider supplying contig lengths and region slices (e.g. from indexed FASTA in `bio/io`). *)
  type ref_source = {
    contigLength : string -> Int64.int option,
    fetch : BioCoord.region -> BioSeq.seq
  }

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
    reference : ref_source option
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
    header : sam_header,
    nextRecord : unit -> sam_record option
  } -> engine

  (* `nextColumn eng` advances and returns the next pileup `column`, or `NONE` at EOF.

     Raises: `BioError.BioError` with `Format` if input records are not coordinate-sorted. *)
  val nextColumn : engine -> column option

  (* `callLocus {priorHet} col` computes exact diploid error-model genotype likelihoods (`PL`) and consensus call for `col`. *)
  val callLocus : {priorHet : real} -> column -> locus_call

  (* `locusCallToVcf (hdr, sampleName, call)` converts a non-reference `locus_call` into a `BioPopGen.variant_record` (VCF record in `bio/io`). *)
  val locusCallToVcf : BioPopGen.vcf_header * string * locus_call -> BioPopGen.variant_record

  (* `summarizeDepth {thresholds} (eng, region)` streams `eng` over `region` in bounded memory to compute `depth_summary`. *)
  val summarizeDepth : {thresholds : int list} -> engine * BioCoord.region -> depth_summary
end
