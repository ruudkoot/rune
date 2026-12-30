(* Pure immutable quasi-Monte Carlo (QMC) low-discrepancy sequences and Latin
   Hypercube designs.

   Shared across `lib/math/float` (`Integrate` QMC quadrature), `lib/stats`
   (Genz multivariate Normal/t CDF, G05 simulation), `lib/ml` (`MlHpo`),
   `lib/finance` (`MonteCarlo`), and `lib/math/opt` (global optimization).

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G05` (`g05yl`, `g05ym`, `g05yn`, `g05yp`,
   `g05yq`); SciPy `scipy.stats.qmc` (`Sobol`, `Halton`, `LatinHypercube`). *)
signature QMC =
sig
  (* ---- Sequence families and scrambling ---- *)

  (* Supported low-discrepancy sequence constructions. *)
  datatype sequence =
      Sobol        (* Sobol digital net using Joe-Kuo (2010) direction numbers (up to 21,201 dimensions). *)
    | Halton       (* Halton radical-inverse prime-base sequence. *)
    | Faure        (* Faure base-p digital sequence over the smallest prime `p >= dim`. *)
    | Niederreiter (* Niederreiter base-2 digital net over irreducible polynomials in `GF(2)[x]`. *)

  (* Optional randomization preserving low discrepancy for unbiased variance estimation. *)
  datatype scrambling =
      Unscrambled                  (* Pure deterministic low-discrepancy point set. *)
    | DigitalShift of Random.gen   (* Cranley-Patterson / XOR digital shift seeded by `Random.gen`. *)
    | OwenScramble of Random.gen   (* Nested uniform / Matousek linear matrix scrambling (LMS + digital shift). *)

  (* Immutable quasi-random sequence state; every draw returns the updated state. *)
  type state

  (* ---- Lifecycle and point generation ---- *)

  (* `init {sequence, dim, scrambling, skip}` creates a `dim`-dimensional QMC generator starting at point index `skip >= 0`.

     Raises: `Domain` if `dim < 1`, `dim` exceeds the sequence's maximum dimension, or `skip < 0`.

     Equivalents: NAG `g05yl` (`nag_rand_quasi_init`), `g05yn` (`nag_rand_quasi_init_scrambled`). *)
  val init : {
    sequence : sequence,
    dim : int,
    scrambling : scrambling,
    skip : int
  } -> state

  (* `dim s` returns the dimension of points produced by `s`. *)
  val dim : state -> int

  (* `index s` returns the 0-based index of the next point to be drawn from `s`. *)
  val index : state -> int

  (* `fastForward (k, s)` advances `s` by `k >= 0` points in O(dim) Gray-code / radical-inverse time.

     Raises: `Domain` if `k < 0`. *)
  val fastForward : int * state -> state

  (* `next s` produces the next point in `[0, 1)^dim` as an unboxed `RealVector.vector` and returns `(pt, s')`. *)
  val next : state -> RealVector.vector * state

  (* `take (n, s)` produces `n` consecutive points in `[0, 1)^dim` and returns `(pts, s')`.

     Raises: `Domain` if `n < 0`.

     Equivalents: NAG `g05ym` (`nag_rand_quasi_uniform`). *)
  val take : int * state -> RealVector.vector vector * state

  (* ---- Latin Hypercube Sampling ---- *)

  (* `latinHypercube {dim, n, centered, rng}` generates an `n`-point stratified Latin Hypercube sample in `[0, 1)^dim`.

     When `centered = true`, points sit at stratum midpoints; otherwise each stratum is jittered uniformly via `rng`.

     Raises: `Domain` if `dim < 1` or `n < 1`.

     Equivalents: SciPy `scipy.stats.qmc.LatinHypercube`. *)
  val latinHypercube : {
    dim : int,
    n : int,
    centered : bool,
    rng : Random.gen
  } -> RealVector.vector vector * Random.gen
end
