(* HMMER3 Plan-7 Profile Hidden Markov Models: construction from `BioMsa.msa`,
   HMMER3 `.hmm` text parser/writer, Viterbi, Forward, Backward, posterior
   state decoding, log-odds bit-scores, and Baum-Welch parameter estimation.

   Area: Science and engineering *)
signature BIO_HMM =
sig
  (* ---- Types ---- *)

  (* Immutable HMMER3 Plan-7 profile HMM with Match (`M`), Insert (`I`), and Delete (`D`) nodes. *)
  type profile

  (* Single state along a Viterbi or posterior-decoded path. *)
  datatype state =
      StateMatch of int   (* 1-based profile node `k` emitting a sequence residue. *)
    | StateInsert of int  (* 1-based profile node `k` emitting an inserted residue. *)
    | StateDelete of int  (* 1-based profile node `k` silent deletion. *)
    | StateFlankN         (* N-terminal unaligned flanking state. *)
    | StateFlankC         (* C-terminal unaligned flanking state. *)
    | StateFlankJ         (* Multi-hit joining state between domains. *)

  (* Alignment mode for Plan-7 scoring. *)
  datatype score_mode =
      LocalUniHit    (* Local single-domain alignment (HMMER3 default). *)
    | LocalMultiHit  (* Local multi-domain alignment allowing `J` loops. *)
    | GlocalUniHit   (* Full-model glocal single-domain alignment. *)

  (* Viterbi decoding result with bit-score and aligned path. *)
  type viterbi_result = {
    logOddsBits : real,
    path : state vector,
    seqStart : int,
    seqStop : int,
    modelStart : int,
    modelStop : int
  }

  (* Forward-Backward posterior decoding summary. *)
  type forward_backward_result = {
    forwardLogOddsBits : real,
    posteriorMatchProbs : real vector (* Per-sequence-position posterior probability of being in any `Match` state. *)
  }

  (* ---- Construction & HMMER3 .hmm Codec ---- *)

  (* `buildFromMsa {name, maxGapFrac, pseudocount} m` constructs a Plan-7 profile HMM from `m`.

     Raises: `BioError.BioError` with `InvalidArgument` if no match columns survive `maxGapFrac`. *)
  val buildFromMsa : {
    name : string,
    maxGapFrac : real,
    pseudocount : real
  } -> BioMsa.msa -> profile

  (* `nameOf p` returns the profile name of `p`. *)
  val nameOf : profile -> string

  (* `alphabetOf p` returns the sequence alphabet (`Dna`, `Rna`, or `Protein`) of `p`. *)
  val alphabetOf : profile -> BioSeq.alphabet

  (* `modelLength p` returns the number of match nodes `M` in `p`. *)
  val modelLength : profile -> int

  (* `parseHmmer3 lim text` parses one or more HMMER3/f `.hmm` profiles from `text`.

     Raises: `BioError.BioError` with `Format` or `LimitExceeded`. *)
  val parseHmmer3 : BioLimits.limits -> string -> profile list

  (* `formatHmmer3 p` serializes `p` into valid HMMER3/f `.hmm` text format. *)
  val formatHmmer3 : profile -> string

  (* ---- Scoring, Decoding & Baum-Welch ---- *)

  (* `viterbi mode (p, seq)` finds the optimal Plan-7 state path and log-odds bit-score of `seq` against `p`. *)
  val viterbi : score_mode -> profile * BioSeq.seq -> viterbi_result

  (* `forward mode (p, seq)` computes the full Forward log-odds bit-score summing over all valid paths in log-space. *)
  val forward : score_mode -> profile * BioSeq.seq -> real

  (* `forwardBackward mode (p, seq)` computes the Forward log-odds score and per-position posterior match probabilities. *)
  val forwardBackward : score_mode -> profile * BioSeq.seq -> forward_backward_result

  (* `baumWelch {mode, maxIters, tol} (p, seqs)` refines emission and transition probabilities of `p` via EM on `seqs`. *)
  val baumWelch : {
    mode : score_mode,
    maxIters : int,
    tol : real
  } -> profile * BioSeq.seq list -> {profile : profile, logLikelihood : real, iterations : int}
end
