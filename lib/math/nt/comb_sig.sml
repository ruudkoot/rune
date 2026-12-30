(* Exact combinatorics: factorials, binomials, multinomials, Fibonacci,
   Stirling, Bell, Catalan, Eulerian, harmonic, Bernoulli, and Euler numbers,
   integer partitions, and combinatorial enumerations.

   Area: Mathematics

   Equivalents: Magma V2.30 `Factorial`, `Binomial`, `Multinomial`, `Fibonacci`,
   `StirlingFirst`, `StirlingSecond`, `Bell`, `Catalan`, `EulerianNumber`,
   `Partitions`, `RestrictedPartitions`, `NumberOfPartitions`,
   `ConjugatePartition`, `Subsets`, `Permutations`; PARI/GP `factorial`,
   `binomial`, `fibonacci`, `stirling`, `harmonic`, `bernfrac`, `bernreal`,
   `bernvec`, `eulerfrac`, `eulerreal`, `eulervec`, `numbpart`, `partitions`;
   FLINT `partitions.h`, `bernoulli.h`; SymPy `combinatorics`. *)
signature COMB =
sig
  (* ---- Partition bounds ---- *)

  (* Optional constraints on integer partitions (`partitions` / `partitionCount`). *)
  type part_opts = {
    maxPart : int option,      (* Largest allowed part (`NONE` = unbounded). *)
    minPart : int option,      (* Smallest allowed part (`NONE` = `1`). *)
    maxLen : int option,       (* Maximum number of parts. *)
    minLen : int option        (* Minimum number of parts. *)
  }

  (* Unconstrained partition options. *)
  val unconstrainedPart : part_opts

  (* ---- Factorials, binomials, multinomials, Fibonacci, Stirling, Bell, Catalan, Eulerian, harmonic ---- *)

  (* `factorial n` computes exact `n!` via binary splitting (`n >= 0`).

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: Magma V2.30 `Factorial`; PARI/GP `factorial`; FLINT `fmpz_fac_ui`. *)
  val factorial : int -> IntInf.int

  (* `binomial (n, k)` computes exact integer binomial coefficient `C(n, k)` for any `n in Z` and `k in Z`.

     Equivalents: Magma V2.30 `Binomial`; PARI/GP `binomial`; FLINT `fmpz_bin_uiui`; Mathematica `Binomial`. *)
  val binomial : IntInf.int * int -> IntInf.int

  (* `binomialRow n` returns `[C(n, 0), C(n, 1), ..., C(n, n)]` for `n >= 0`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `binomial(n)`. *)
  val binomialRow : int -> IntInf.int vector

  (* `multinomial (n, ks)` computes exact `n! / (k_1! * ... * k_m!)` where `k_i >= 0` and `sum ks = n`.

     Raises: `MathError.Error` with `Domain` if `n < 0`, any part is negative, or `sum ks <> n`.

     Equivalents: Magma V2.30 `Multinomial`; SymPy `multinomial_coefficients`. *)
  val multinomial : int * int list -> IntInf.int

  (* `fibonacci n` computes exact `F_n` for any signed integer `n` in `O(M(n))` fast doubling.

     Equivalents: Magma V2.30 `Fibonacci`; PARI/GP `fibonacci`; FLINT `fmpz_fib_ui`; Mathematica `Fibonacci`. *)
  val fibonacci : int -> IntInf.int

  (* `stirling1 (n, k)` computes the signed Stirling number of the first kind `s(n, k)`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: Magma V2.30 `StirlingFirst`; PARI/GP `stirling(n, k, 1)`; FLINT `arith_stirling_number_1`. *)
  val stirling1 : int * int -> IntInf.int

  (* `stirling1Unsigned (n, k)` computes the unsigned Stirling number of the first kind `c(n, k) = |s(n, k)|`.

     Counts permutations of `n` elements having exactly `k` disjoint cycles.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: Magma V2.30 `StirlingFirst` (unsigned); FLINT `arith_stirling_number_1u`; SymPy `stirling(..., kind=1, signed=False)`. *)
  val stirling1Unsigned : int * int -> IntInf.int

  (* `stirling2 (n, k)` computes the Stirling number of the second kind `S(n, k)`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: Magma V2.30 `StirlingSecond`; PARI/GP `stirling(n, k, 2)`; FLINT `arith_stirling_number_2`. *)
  val stirling2 : int * int -> IntInf.int

  (* `bell n` computes the exact `n`-th Bell number `B_n`, the number of set partitions of an `n`-element set.

     Raises: `MathError.Error` with `Domain` if `n < 0`, or `Budget` if `n` exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `Bell`; FLINT `arith_bell_number`; SymPy `bell`. *)
  val bell : int -> IntInf.int

  (* `catalan n` computes the exact `n`-th Catalan number `C_n = C(2n, n) / (n + 1)` (`n >= 0`).

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: Magma V2.30 `Catalan`; SymPy `catalan`; Mathematica `CatalanNumber`. *)
  val catalan : int -> IntInf.int

  (* `eulerian (n, k)` computes the first-order Eulerian number `A(n, k)` of permutations of `1..n` with `k` ascents.

     Follows the convention `A(0, 0) = 1` and `A(n, k) = 0` outside `0 <= k < n` (for `n > 0`).

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: Magma V2.30 `EulerianNumber`; SymPy `eulerian`. *)
  val eulerian : int * int -> IntInf.int

  (* `harmonic (n, r)` computes the exact generalized harmonic number `H_n^(r) = sum_{k=1}^n 1/k^r` (`n >= 0`, `r >= 1`).

     Raises: `MathError.Error` with `Domain` if `n < 0` or `r < 1`.

     Equivalents: PARI/GP `harmonic`; Mathematica `HarmonicNumber`. *)
  val harmonic : int * int -> Rational.t

  (* ---- Bernoulli and Euler numbers ---- *)

  (* `bernFrac n` returns the exact `n`-th Bernoulli number `B_n` (`B_1 = ~1/2`).

     Raises: `MathError.Error` with `Domain` if `n < 0`, or `Budget` if `n` exceeds budget.

     Equivalents: Magma V2.30 `BernoulliNumber`; PARI/GP `bernfrac`; FLINT `bernoulli_fmpq_ui`; Mathematica `BernoulliB`. *)
  val bernFrac : int -> Rational.t

  (* `bernReal prec n` returns `B_n` as a certified `RealBall.t` at `prec` bits.

     Raises: `MathError.Error` with `Precision` if `prec < 1`, or `Domain` if `n < 0`.

     Equivalents: PARI/GP `bernreal`. *)
  val bernReal : int -> int -> RealBall.t

  (* `bernVec n` returns `[B_0, B_2, B_4, ..., B_{2n}]` efficiently.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `bernvec`. *)
  val bernVec : int -> Rational.t vector

  (* `eulerFrac n` returns the exact `n`-th Euler number `E_n` (`E_0 = 1, E_2 = ~1, E_4 = 5, ...`).

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: Magma V2.30 `EulerNumber`; PARI/GP `eulerfrac`; FLINT `arith_euler_number`; Mathematica `EulerE`. *)
  val eulerFrac : int -> IntInf.int

  (* `eulerReal prec n` returns `E_n` as a certified `RealBall.t` at `prec` bits.

     Raises: `MathError.Error` with `Precision` if `prec < 1`, or `Domain` if `n < 0`.

     Equivalents: PARI/GP `eulerreal`. *)
  val eulerReal : int -> int -> RealBall.t

  (* `eulerVec n` returns `[E_0, E_2, E_4, ..., E_{2n}]`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `eulervec`. *)
  val eulerVec : int -> IntInf.int vector

  (* ---- Integer partitions ---- *)

  (* `numbPart n` computes the exact unrestricted partition count `p(n)` via Hardy-Ramanujan-Rademacher (`BallCalc` + `RealBall`).

     Equivalents: Magma V2.30 `NumberOfPartitions`; PARI/GP `numbpart`; FLINT `partitions_fmpz_ui`; Mathematica `PartitionsP`. *)
  val numbPart : int -> IntInf.int

  (* `partitionCount opts n` counts integer partitions of `n` matching `opts` exactly without enumerating them.

     Delegates to `numbPart` when `opts` is unconstrained, and uses exact dynamic programming otherwise.

     Raises: `MathError.Error` with `Domain` on invalid `opts`, or `Budget` if DP table size exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `NumberOfPartitions`; PARI/GP `numbpart`. *)
  val partitionCount : part_opts -> int -> IntInf.int

  (* `partitions opts n` enumerates all partitions of `n` matching `opts` as ascending part vectors.

     Raises: `MathError.Error` with `Domain` on invalid `opts`, or `Budget` if output exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `Partitions`; PARI/GP `partitions`. *)
  val partitions : part_opts -> int -> int vector list

  (* `restrictedPartitions (n, allowed)` enumerates partitions of `n` using only positive parts from `allowed`.

     Each partition is returned as a weakly decreasing list of positive integers. Returns `[]` for `n < 0` and `[[]]` for `n = 0`.

     Raises: `MathError.Error` with `Domain` if any element of `allowed` is `<= 0`, or `Budget` if output exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `RestrictedPartitions`. *)
  val restrictedPartitions : int * int list -> int list list

  (* `conjugatePartition lambda` returns the conjugate (transpose) partition `lambda'` of a weakly decreasing positive partition.

     Raises: `MathError.Error` with `Domain` if any part is `<= 0` or `lambda` is not weakly decreasing.

     Equivalents: Magma V2.30 `ConjugatePartition`; SymPy `Partition.conjugate`. *)
  val conjugatePartition : int list -> int list

  (* `dominates (lambda, mu)` tests dominance order `lambda >=_D mu` on weakly decreasing positive partitions.

     Returns `true` iff `sum lambda = sum mu` and every prefix sum of `lambda` is `>=` the corresponding prefix sum of `mu`.

     Raises: `MathError.Error` with `Domain` if either input is not a valid weakly decreasing positive partition.

     Equivalents: Magma V2.30 `Dominates`; SymPy `Partition.dominates`. *)
  val dominates : int list * int list -> bool

  (* ---- Subsets, permutations, derangements, and compositions ---- *)

  (* `kSubsets (xs, k)` returns all `k`-element combinations of `xs` preserving relative element order.

     Returns `[]` when `k > length xs`.

     Raises: `MathError.Error` with `Domain` if `k < 0`, or `Budget` if `C(length xs, k)` exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `Subsets`. *)
  val kSubsets : 'a list * int -> 'a list list

  (* `permutations xs` returns all `n!` permutations of `xs` in lexicographic index order.

     Raises: `MathError.Error` with `Budget` if `(length xs)!` exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `Permutations`. *)
  val permutations : 'a list -> 'a list list

  (* `derangementCount n` computes the exact subfactorial `!n`, the number of fixed-point-free permutations of `n` elements.

     Raises: `MathError.Error` with `Domain` if `n < 0`, or `Budget` if `n` exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `NumberOfDerangements`; SymPy `subfactorial`. *)
  val derangementCount : int -> IntInf.int

  (* `derangements n` enumerates all fixed-point-free permutations of `[1, ..., n]` in lexicographic order.

     Raises: `MathError.Error` with `Domain` if `n < 0`, or `Budget` if `!n` exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `Derangements`. *)
  val derangements : int -> int list list

  (* `compositions (n, kOpt)` enumerates ordered positive-integer compositions of `n` (of exact length `k` when `SOME k`).

     Returns `[[]]` for `(0, NONE)` and `(0, SOME 0)`, and `[]` when no composition exists.

     Raises: `MathError.Error` with `Domain` if `n < 0` or `k < 0`, or `Budget` if count exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `Compositions`; SymPy `ordered_partitions`. *)
  val compositions : int * int option -> int list list
end
