(* Low-Density Parity-Check (LDPC) binary codes stored directly in
   `SparseExactCore.csr`, with Gallager, Margulis, and quasi-cyclic
   constructions, Tanner graphs via `lib/graph`, exact girth and degree
   distributions, and iterative LLR sum-product and normalized min-sum
   belief-propagation decoding (Magma V2.30 Chapter `H167`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H167`, `LDPCCode`, `GallagerCode`, `MargulisCode`,
   `RegularLDPCEnsemble`, `LDPCGirth`, `LDPCDensity`, `TannerGraph`,
   `LDPCDecode`. *)
signature LDPC_CODE =
sig
  (* ---- Types ---- *)

  (* Immutable sparse binary LDPC code defined by an `m`-by-`n` parity-check matrix in `SparseExactCore.csr`. *)
  type t

  (* Outcome of iterative belief-propagation decoding on a Tanner graph. *)
  type bp_result = {
    codeword : bool vector, (* Hard-decision decoded bit vector of length `n`. *)
    converged : bool,       (* `true` iff `syndromeWeight = 0` (valid codeword reached). *)
    iterations : int,       (* Number of BP iterations executed (`0` if input already valid). *)
    syndromeWeight : int    (* Number of unsatisfied parity checks in `codeword`. *)
  }

  (* Variable-node and check-node degree histograms `(degree, count)` sorted ascending. *)
  type degree_dist = {
    varDegrees : (int * int) list,   (* Sorted `(deg, count)` across all `n` variable nodes. *)
    checkDegrees : (int * int) list  (* Sorted `(deg, count)` across all `m` check nodes. *)
  }

  (* ---- Construction ---- *)

  (* `fromParityCheck h` wraps sparse binary CSR parity-check matrix `h` as an LDPC code.

     Equivalents: Magma V2.30 `LDPCCode`. *)
  val fromParityCheck : bool SparseExactCore.csr -> t

  (* `fromTriplets {rows, cols, ones}` builds a binary LDPC code from 0-based `(check, var)` nonzero positions.

     Duplicate `(i, j)` entries are summed modulo `2`.

     Raises: `MathError.Error` with `Domain` if dimensions or indices are out of range. *)
  val fromTriplets : {rows : int, cols : int, ones : (int * int) list} -> t

  (* `gallager bdg spec` builds a deterministic regular `(colWeight, rowWeight)` Gallager LDPC code of length `n`.

     Requires `colWeight >= 2`, `rowWeight >= 2`, `rowWeight | n`, and `n > 0`.

     Raises: `MathError.Error` with `Domain` on invalid parameters or `Budget` if oversized.

     Equivalents: Magma V2.30 `GallagerCode`, `RegularLDPCEnsemble`. *)
  val gallager : CodeBudget.t -> {n : int, colWeight : int, rowWeight : int, seed : Word64.word} -> t

  (* `margulis bdg p` constructs the algebraic `(3, 6)`-regular Margulis LDPC code over `PSL_2(F_p)` for prime `p >= 5`.

     Produces length `n = p * (p^2 - 1)` and `m = p * (p^2 - 1) / 2` parity checks.

     Raises: `MathError.Error` with `NotPrime`, `Domain` if `p < 5`, or `Budget` if `n` exceeds budget.

     Equivalents: Magma V2.30 `MargulisCode`. *)
  val margulis : CodeBudget.t -> int -> t

  (* `quasiCyclic bdg {circulantSize, shifts}` builds a quasi-cyclic LDPC code lifted by circulant size `z`.

     Each base entry is `NONE` (zero `z`-by-`z` block) or `SOME s` (circulant shift right by `s mod z`).

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget` if invalid or oversized. *)
  val quasiCyclic : CodeBudget.t -> {circulantSize : int, shifts : int option vector vector} -> t

  (* ---- Inspection, Tanner graph, girth, and syndromes ---- *)

  (* `parityCheckMatrix c` returns the underlying sparse CSR parity-check matrix `H`. *)
  val parityCheckMatrix : t -> bool SparseExactCore.csr

  (* `length c` returns the block length `n` (number of variable nodes). *)
  val length : t -> int

  (* `numChecks c` returns the number of parity checks `m` (rows of `H`). *)
  val numChecks : t -> int

  (* `nnz c` returns the number of 1-entries in `H`. *)
  val nnz : t -> int

  (* `density c` returns the exact rational matrix density `nnz / (m * n)` (`0` if `m * n = 0`).

     Equivalents: Magma V2.30 `LDPCDensity`. *)
  val density : t -> Rational.t

  (* `designRate c` returns the exact design rate `max(0, n - m) / n` (`0` if `n = 0`). *)
  val designRate : t -> Rational.t

  (* `exactRank bdg c` computes the exact GF(2) rank of `H` via `SparseExactCore.rank`. *)
  val exactRank : CodeBudget.t -> t -> int

  (* `tannerGraph c` builds the undirected bipartite Tanner graph on `n + m` vertices (`0..n-1` variables, `n..n+m-1` checks).

     Equivalents: Magma V2.30 `TannerGraph`. *)
  val tannerGraph : t -> GraphCsr.t

  (* `girth c` computes the exact length of a shortest cycle in the Tanner graph of `c`, or `NONE` if acyclic.

     Equivalents: Magma V2.30 `LDPCGirth`. *)
  val girth : t -> int option

  (* `degreeDistribution c` computes the variable-node and check-node degree histograms of `c`. *)
  val degreeDistribution : t -> degree_dist

  (* `syndrome (c, v)` computes the binary syndrome `H * v^T` over `F_2`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length v <> length c`. *)
  val syndrome : t * bool vector -> bool vector

  (* `isCodeword (c, v)` returns `true` iff `H * v^T = 0` over `F_2`. *)
  val isCodeword : t * bool vector -> bool

  (* `toLinCode bdg c` converts a small LDPC code into a dense `LinCode.t` over `F_2`.

     Raises: `MathError.Error` with `Budget` if dimensions exceed `#math bdg`. *)
  val toLinCode : CodeBudget.t -> t -> LinCode.t

  (* ---- Belief-propagation decoding ---- *)

  (* `bscLlrs {crossover, received}` maps BSC received bits and crossover probability `p in (0, 0.5)` to channel LLRs.

     Positive LLR favors bit `0` (`false`); negative LLR favors bit `1` (`true`).

     Raises: `MathError.Error` with `Domain` if `crossover <= 0.0` or `crossover >= 0.5`. *)
  val bscLlrs : {crossover : real, received : bool vector} -> real vector

  (* `decodeBP bdg (c, channelLlrs)` runs iterative LLR sum-product belief propagation bounded by `#maxBpIters bdg`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length channelLlrs <> length c` or `Budget` if `#maxBpIters bdg < 1`.

     Equivalents: Magma V2.30 `LDPCDecode`. *)
  val decodeBP : CodeBudget.t -> t * real vector -> bp_result

  (* `decodeMinSum bdg {scale} (c, channelLlrs)` runs normalized min-sum belief propagation bounded by `#maxBpIters bdg`.

     Raises: `MathError.Error` with `Domain` if `scale <= 0.0`, `DimensionMismatch` on wrong length, or `Budget` if `#maxBpIters bdg < 1`.

     Equivalents: Magma V2.30 `LDPCDecode` (min-sum). *)
  val decodeMinSum : CodeBudget.t -> {scale : real} -> t * real vector -> bp_result
end
