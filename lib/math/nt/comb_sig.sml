(* Exact combinatorics: factorials, binomials, Fibonacci, Stirling numbers,
   harmonic numbers, Bernoulli and Euler numbers, and integer partitions.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `factorial`, `binomial`, `fibonacci`, `stirling`,
   `harmonic`, `bernfrac`, `bernreal`, `bernvec`, `eulerfrac`, `eulerreal`,
   `eulervec`, `numbpart`, `partitions`; FLINT `partitions.h`, `bernoulli.h`;
   SymPy `combinatorics`; Mathematica `PartitionsP`, `BernoulliB`, `EulerE`. *)
signature COMB =
sig
  (* ---- Partition bounds ---- *)

  (* Optional constraints on integer partitions (`partitions` / `forPart`). *)
  type part_opts = {
    maxPart : int option,      (* Largest allowed part (`NONE` = unbounded). *)
    minPart : int option,      (* Smallest allowed part (`NONE` = `1`). *)
    maxLen : int option,       (* Maximum number of parts. *)
    minLen : int option        (* Minimum number of parts. *)
  }

  (* Unconstrained partition options. *)
  val unconstrainedPart : part_opts

  (* ---- Factorials, binomials, Fibonacci, Stirling, harmonic ---- *)

  (* `factorial n` computes exact `n!` via binary splitting (`n >= 0`).

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `factorial`; FLINT `fmpz_fac_ui`. *)
  val factorial : int -> IntInf.int

  (* `binomial (n, k)` computes exact integer binomial coefficient `C(n, k)` for any `n in Z` and `k in Z`.

     Equivalents: PARI/GP `binomial`; FLINT `fmpz_bin_uiui`; Mathematica `Binomial`. *)
  val binomial : IntInf.int * int -> IntInf.int

  (* `binomialRow n` returns `[C(n, 0), C(n, 1), ..., C(n, n)]` for `n >= 0`.

     Equivalents: PARI/GP `binomial(n)`. *)
  val binomialRow : int -> IntInf.int vector

  (* `fibonacci n` computes exact `F_n` for any signed integer `n` in `O(M(n))` fast doubling.

     Equivalents: PARI/GP `fibonacci`; FLINT `fmpz_fib_ui`; Mathematica `Fibonacci`. *)
  val fibonacci : int -> IntInf.int

  (* `stirling1 (n, k)` computes the signed Stirling number of the first kind `s(n, k)`.

     Equivalents: PARI/GP `stirling(n, k, 1)`; FLINT `arith_stirling_number_1`. *)
  val stirling1 : int * int -> IntInf.int

  (* `stirling2 (n, k)` computes the Stirling number of the second kind `S(n, k)`.

     Equivalents: PARI/GP `stirling(n, k, 2)`; FLINT `arith_stirling_number_2`. *)
  val stirling2 : int * int -> IntInf.int

  (* `harmonic (n, r)` computes the exact generalized harmonic number `H_n^(r) = sum_{k=1}^n 1/k^r` (`n >= 0`, `r >= 1`).

     Equivalents: PARI/GP `harmonic`; Mathematica `HarmonicNumber`. *)
  val harmonic : int * int -> Rational.t

  (* ---- Bernoulli and Euler numbers ---- *)

  (* `bernFrac n` returns the exact `n`-th Bernoulli number `B_n` (`B_1 = ~1/2`).

     Equivalents: PARI/GP `bernfrac`; FLINT `bernoulli_fmpq_ui`; Mathematica `BernoulliB`. *)
  val bernFrac : int -> Rational.t

  (* `bernReal prec n` returns `B_n` as a certified `RealBall.t` at `prec` bits.

     Equivalents: PARI/GP `bernreal`. *)
  val bernReal : int -> int -> RealBall.t

  (* `bernVec n` returns `[B_0, B_2, B_4, ..., B_{2n}]` efficiently.

     Equivalents: PARI/GP `bernvec`. *)
  val bernVec : int -> Rational.t vector

  (* `eulerFrac n` returns the exact `n`-th Euler number `E_n` (`E_0 = 1, E_2 = ~1, E_4 = 5, ...`).

     Equivalents: PARI/GP `eulerfrac`; FLINT `arith_euler_number`; Mathematica `EulerE`. *)
  val eulerFrac : int -> IntInf.int

  (* `eulerReal prec n` returns `E_n` as a certified `RealBall.t` at `prec` bits.

     Equivalents: PARI/GP `eulerreal`. *)
  val eulerReal : int -> int -> RealBall.t

  (* `eulerVec n` returns `[E_0, E_2, E_4, ..., E_{2n}]`.

     Equivalents: PARI/GP `eulervec`. *)
  val eulerVec : int -> IntInf.int vector

  (* ---- Integer partitions ---- *)

  (* `numbPart n` computes the exact unrestricted partition count `p(n)` via Hardy-Ramanujan-Rademacher (`BallCalc` + `RealBall`).

     Equivalents: PARI/GP `numbpart`; FLINT `partitions_fmpz_ui`; Mathematica `PartitionsP`. *)
  val numbPart : int -> IntInf.int

  (* `partitions opts n` enumerates all partitions of `n` matching `opts` as ascending part vectors.

     Raises: `MathError.Error` with `Budget` if output exceeds `MathBudget.default`.

     Equivalents: PARI/GP `partitions`. *)
  val partitions : part_opts -> int -> int vector list
end
