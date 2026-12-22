(* Full-text and k-mer sequence indexing: O(n) SA-IS suffix array, Kasai LCP
   array, Burrows-Wheeler Transform (BWT), sampled FM-index with backward
   search and seed-and-extend approximate search, minimizer hash indexes, and
   Position Weight Matrix (PWM / PSSM) motif scanning with exact DP p-values.

   Area: Science and engineering *)
signature BIO_FM_INDEX =
sig
  (* ---- Types ---- *)

  (* Immutable compressed FM-index over a text or concatenated reference genome. *)
  type fm_index

  (* Immutable minimizer / syncmer seed index mapping 64-bit hashes to `(seqIdx, pos, isRev)` anchors. *)
  type minimizer_index

  (* Seed-and-extend match returned by approximate search or minimizer chaining. *)
  type search_hit = {
    pos : int,
    length : int,
    editDistance : int,
    isReverse : bool
  }

  (* Position Weight Matrix / Position-Specific Scoring Matrix for DNA or protein motif scanning. *)
  type pwm

  (* Single PWM motif hit exceeding a score or p-value threshold. *)
  type motif_hit = {
    pos : int,
    strand : BioCoord.strand,
    score : real,
    pValue : real
  }

  (* ---- SA-IS Suffix Array, LCP & BWT ---- *)

  (* `suffixArray s` computes the exact 0-based suffix array of `s` in O(n) time via SA-IS. *)
  val suffixArray : Word8Vector.vector -> int vector

  (* `lcpArray (s, sa)` computes the Longest Common Prefix array from `(s, sa)` in O(n) time via Kasai's algorithm. *)
  val lcpArray : Word8Vector.vector * int vector -> int vector

  (* `bwt s` computes the Burrows-Wheeler Transform and primary index of `s`. *)
  val bwt : Word8Vector.vector -> {bwt : Word8Vector.vector, primaryIndex : int}

  (* `invertBwt {bwt, primaryIndex}` reconstructs the original byte vector in O(n) time via LF-mapping. *)
  val invertBwt : {bwt : Word8Vector.vector, primaryIndex : int} -> Word8Vector.vector

  (* ---- FM-Index ---- *)

  (* `buildFmIndex {occSampleRate, saSampleRate} seq` constructs a sampled FM-index over `seq`.

     Raises: `BioError.BioError` with `InvalidArgument` if sample rates are `<= 0`. *)
  val buildFmIndex : {occSampleRate : int, saSampleRate : int} -> BioSeq.seq -> fm_index

  (* `fmLength idx` returns the indexed sequence length. *)
  val fmLength : fm_index -> int

  (* `fmCount (idx, pattern)` counts exact occurrences of `pattern` in O(|pattern|) via backward search. *)
  val fmCount : fm_index * BioSeq.seq -> int

  (* `fmLocate (idx, pattern)` locates all 0-based start offsets of `pattern` in `idx`. *)
  val fmLocate : fm_index * BioSeq.seq -> int list

  (* `fmSearchApprox {maxEdits, checkRevComp} (idx, pattern)` finds all approximate occurrences within `maxEdits` using pigeonhole seeds + Myers verification. *)
  val fmSearchApprox : {
    maxEdits : int,
    checkRevComp : bool
  } -> fm_index * BioSeq.seq -> search_hit list

  (* ---- Minimizer Index ---- *)

  (* `buildMinimizerIndex {k, w, canonical} seqs` indexes `(w, k)`-minimizers across `seqs`. *)
  val buildMinimizerIndex : {k : int, w : int, canonical : bool} -> BioSeq.seq vector -> minimizer_index

  (* `queryMinimizers (idx, query)` returns `(targetIdx, targetPos, queryPos, sameStrand)` seed anchors for `query`. *)
  val queryMinimizers : minimizer_index * BioSeq.seq -> {
    targetIdx : int,
    targetPos : int,
    queryPos : int,
    sameStrand : bool
  } list

  (* ---- PWM / PSSM Motif Scanning ---- *)

  (* `pwmFromCounts {alphabet, counts, background, pseudocount}` builds a log-odds PWM from position count columns.

     Raises: `BioError.BioError` with `InvalidArgument` if `counts` is empty or invalid. *)
  val pwmFromCounts : {
    alphabet : BioSeq.alphabet,
    counts : (char * real) list vector,
    background : (char * real) list,
    pseudocount : real
  } -> pwm

  (* `pwmFromMsa {background, pseudocount} m` constructs a log-odds PWM directly from `m`. *)
  val pwmFromMsa : {background : (char * real) list, pseudocount : real} -> BioMsa.msa -> pwm

  (* `pwmLength p` returns the motif width in residues. *)
  val pwmLength : pwm -> int

  (* `pwmThresholdForPValue (p, alpha)` computes the exact score threshold achieving background p-value `<= alpha` via score-distribution DP. *)
  val pwmThresholdForPValue : pwm * real -> real

  (* `scanPwm {pValueThreshold, bothStrands} (p, seq)` scans `seq` and returns all motif hits meeting `pValueThreshold`. *)
  val scanPwm : {pValueThreshold : real, bothStrands : bool} -> pwm * BioSeq.seq -> motif_hit list
end
