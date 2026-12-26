(* Pairwise and progressive multiple sequence alignment engine: Myers
   bit-parallel Levenshtein edit distance (`edlib`), Needleman-Wunsch,
   Smith-Waterman, semi-global/overlap, linear/affine Gotoh/2-piece dual-affine
   gaps, Hirschberg linear-space traceback, banded/X-drop, Wavefront Alignment
   (WFA), standard substitution matrices (BLOSUM/PAM/EDNAFULL/HOXD70),
   Karlin-Altschul statistics, and progressive MSA.

   Area: Science and engineering *)
signature BIO_ALIGN =
sig
  (* ---- Types ---- *)

  (* Substitution scoring matrix over ASCII sequence symbols. *)
  type subst_matrix

  (* Alignment locality mode. *)
  datatype align_mode =
      Global      (* Needleman-Wunsch end-to-end alignment. *)
    | Local       (* Smith-Waterman highest-scoring local substring alignment. *)
    | SemiGlobal  (* Free end gaps on target (query fits inside target, infix/glocal). *)
    | Overlap     (* Free leading/trailing end gaps for suffix-prefix overlap. *)

  (* Gap penalty model (`gapCost(k)` for gap of length `k >= 1`). *)
  datatype gap_model =
      LinearGap of int (* Penalty `k * ext` (`ext > 0`). *)
    | AffineGap of {openCost : int, extendCost : int} (* Gotoh penalty `openCost + k * extendCost`. *)
    | DualAffineGap of {
        open1 : int, extend1 : int,
        open2 : int, extend2 : int
      } (* KSW2-style 2-piece concave gap penalty `min(o1 + k*e1, o2 + k*e2)`. *)

  (* Algorithmic backend / acceleration strategy for DP alignment. *)
  datatype strategy =
      ExactDp                        (* Standard exact DP with full traceback. *)
    | Hirschberg                     (* Linear-space `O(min(m, n))` exact global/affine traceback. *)
    | Banded of {bandwidth : int}    (* Diagonal band `|i - j| <= bandwidth`. *)
    | XDrop of {drop : int}          (* Early termination when score drops `drop` below peak. *)
    | Wavefront                      (* Wavefront Alignment (WFA) in `O(n * s)` for affine gaps. *)

  (* Myers bit-parallel edit-distance locality mode (matching `edlib`). *)
  datatype myers_mode =
      MyersGlobal  (* `NW`: global Levenshtein distance. *)
    | MyersInfix   (* `HW`: semi-global query-in-target search. *)
    | MyersPrefix  (* `SHW`: prefix of target matching full query. *)

  (* Complete pairwise alignment configuration. *)
  type align_config = {
    mode : align_mode,
    matrix : subst_matrix,
    gaps : gap_model,
    strategy : strategy,
    limits : BioLimits.limits
  }

  (* SAMv1 CIGAR operation (`MIDNSHP=X`) shared with `BioSam`. *)
  datatype cigar_op =
      Match of int    (* `M`: alignment match (sequence match or mismatch). *)
    | Ins of int      (* `I`: insertion to the reference. *)
    | Del of int      (* `D`: deletion from the reference. *)
    | RefSkip of int  (* `N`: skipped region from the reference (intron). *)
    | SoftClip of int (* `S`: soft clipping (clipped bases present in `seq`). *)
    | HardClip of int (* `H`: hard clipping (clipped bases absent from `seq`). *)
    | Pad of int      (* `P`: silent deletion from padded reference. *)
    | SeqMatch of int (* `=`: exact sequence match. *)
    | SeqDiff of int  (* `X`: sequence mismatch. *)

  (* Pairwise alignment result with SAMv1 CIGAR and aligned coordinates. *)
  type alignment = {
    score : int,
    queryStart : int,
    queryStop : int,
    targetStart : int,
    targetStop : int,
    cigar : cigar_op list,
    matches : int,
    mismatches : int,
    gaps : int
  }

  (* Myers bit-parallel edit-distance hit. *)
  type myers_result = {
    editDistance : int,
    targetStart : int,
    targetStop : int,
    cigar : cigar_op list option
  }

  (* Karlin-Altschul local alignment significance parameters and scores. *)
  type karlin_altschul = {
    lambda : real,
    k : real,
    bitScore : real,
    eValue : real
  }

  (* ---- Substitution Matrices ---- *)

  (* `dnaSimple {match, mismatch}` builds a simple DNA match/mismatch substitution matrix. *)
  val dnaSimple : {match : int, mismatch : int} -> subst_matrix

  (* Standard NCBI EDNAFULL IUPAC nucleotide substitution matrix. *)
  val ednafull : subst_matrix

  (* Standard HOXD70 mammalian genomic DNA substitution matrix. *)
  val hoxd70 : subst_matrix

  (* Standard Henikoff BLOSUM45 protein substitution matrix. *)
  val blosum45 : subst_matrix

  (* Standard Henikoff BLOSUM50 protein substitution matrix. *)
  val blosum50 : subst_matrix

  (* Standard Henikoff BLOSUM62 protein substitution matrix. *)
  val blosum62 : subst_matrix

  (* Standard Henikoff BLOSUM80 protein substitution matrix. *)
  val blosum80 : subst_matrix

  (* Standard Henikoff BLOSUM90 protein substitution matrix. *)
  val blosum90 : subst_matrix

  (* Standard Dayhoff PAM30 protein substitution matrix. *)
  val pam30 : subst_matrix

  (* Standard Dayhoff PAM70 protein substitution matrix. *)
  val pam70 : subst_matrix

  (* Standard Dayhoff PAM120 protein substitution matrix. *)
  val pam120 : subst_matrix

  (* Standard Dayhoff PAM250 protein substitution matrix. *)
  val pam250 : subst_matrix

  (* `customMatrix {alphabet, scores, defaultScore}` builds a custom substitution matrix. *)
  val customMatrix : {
    alphabet : BioSeq.alphabet,
    scores : (char * char * int) list,
    defaultScore : int
  } -> subst_matrix

  (* `substScore (m, a, b)` returns the substitution score between symbols `a` and `b`. *)
  val substScore : subst_matrix * char * char -> int

  (* ---- Pairwise Alignment & Myers Bit-Parallel ---- *)

  (* `align cfg (query, target)` computes an optimal alignment of `query` against `target` under `cfg`.

     Raises: `BioError.BioError` with `LimitExceeded` if `m * n > #maxAlignmentCells` for dense DP, or `InvalidArgument` on incompatible strategy/model. *)
  val align : align_config -> BioSeq.seq * BioSeq.seq -> alignment

  (* `myersEditDistance {mode, maxDistance, findCigar} (query, target)` runs O(mn / w) Myers bit-parallel Levenshtein distance.

     Returns `NONE` if `maxDistance` is set and the edit distance exceeds it. *)
  val myersEditDistance : {
    mode : myers_mode,
    maxDistance : int option,
    findCigar : bool
  } -> BioSeq.seq * BioSeq.seq -> myers_result option

  (* `renderPairwise (query, target, aln)` materializes gapped aligned query, midline, and target strings from `aln`. *)
  val renderPairwise : BioSeq.seq * BioSeq.seq * alignment -> {
    alignedQuery : string,
    midline : string,
    alignedTarget : string
  }

  (* `karlinAltschul {matrix, rawScore, queryLen, dbLen}` computes Karlin-Altschul `lambda`, `K`, bit-score, and E-value. *)
  val karlinAltschul : {
    matrix : subst_matrix,
    rawScore : int,
    queryLen : IntInf.int,
    dbLen : IntInf.int
  } -> karlin_altschul

  (* ---- Progressive Multiple Sequence Alignment ---- *)

  (* `progressiveMsa {matrix, gaps, refineIters, limits} seqs` aligns `seqs` via k-mer/pairwise guide tree and iterative profile refinement.

     Raises: `BioError.BioError` with `InvalidArgument` if fewer than 2 sequences are provided. *)
  val progressiveMsa : {
    matrix : subst_matrix,
    gaps : gap_model,
    refineIters : int,
    limits : BioLimits.limits
  } -> (string * BioSeq.seq) list -> BioMsa.msa
end
