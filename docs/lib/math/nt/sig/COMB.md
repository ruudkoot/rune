# signature COMB

[Number Theory](../README.md) &rsaquo; Mathematics &rsaquo; **COMB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/math/nt/comb\_sig.sml](../../../../../lib/math/nt/comb_sig.sml) |

## Synopsis

```sml
signature COMB
structure Comb :> COMB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Comb`](../str/Comb.md) |  | [lib/math/nt/comb.sml](../../../../../lib/math/nt/comb.sml) |

Exact combinatorics: factorials, binomials, multinomials, Fibonacci,
Stirling, Bell, Catalan, Eulerian, harmonic, Bernoulli, and Euler numbers,
integer partitions, and combinatorial enumerations.

**Equivalents** Magma V2.30 `Factorial`, `Binomial`, `Multinomial`, `Fibonacci`,
`StirlingFirst`, `StirlingSecond`, `Bell`, `Catalan`, `EulerianNumber`,
`Partitions`, `RestrictedPartitions`, `NumberOfPartitions`,
`ConjugatePartition`, `Subsets`, `Permutations`; PARI/GP [`factorial`](#val-factorial),
[`binomial`](#val-binomial), [`fibonacci`](#val-fibonacci), `stirling`, [`harmonic`](#val-harmonic), `bernfrac`, `bernreal`,
`bernvec`, `eulerfrac`, `eulerreal`, `eulervec`, `numbpart`, [`partitions`](#val-partitions);
FLINT `partitions.h`, `bernoulli.h`; SymPy `combinatorics`.

## Contents

[Partition bounds](#partition-bounds) &middot;
[Factorials, binomials, multinomials, Fibonacci, Stirling, Bell, Catalan, Eulerian, harmonic](#factorials-binomials-multinomials-fibonacci-stirling-bell-catalan-eulerian-harmonic) &middot;
[Bernoulli and Euler numbers](#bernoulli-and-euler-numbers) &middot;
[Integer partitions](#integer-partitions) &middot;
[Subsets, permutations, derangements, and compositions](#subsets-permutations-derangements-and-compositions)

## Interface

<pre>
signature COMB =
sig
  type <a href="#type-part_opts">part_opts</a> = {
    <a href="#fld-part_opts.maxpart">maxPart</a> : int option,
    <a href="#fld-part_opts.minpart">minPart</a> : int option,
    <a href="#fld-part_opts.maxlen">maxLen</a> : int option,
    <a href="#fld-part_opts.minlen">minLen</a> : int option
  }
  val <a href="#val-unconstrainedpart">unconstrainedPart</a> : part_opts
  val <a href="#val-factorial">factorial</a> : int -&gt; IntInf.int
  val <a href="#val-binomial">binomial</a> : IntInf.int * int -&gt; IntInf.int
  val <a href="#val-binomialrow">binomialRow</a> : int -&gt; IntInf.int vector
  val <a href="#val-multinomial">multinomial</a> : int * int list -&gt; IntInf.int
  val <a href="#val-fibonacci">fibonacci</a> : int -&gt; IntInf.int
  val <a href="#val-stirling1">stirling1</a> : int * int -&gt; IntInf.int
  val <a href="#val-stirling1unsigned">stirling1Unsigned</a> : int * int -&gt; IntInf.int
  val <a href="#val-stirling2">stirling2</a> : int * int -&gt; IntInf.int
  val <a href="#val-bell">bell</a> : int -&gt; IntInf.int
  val <a href="#val-catalan">catalan</a> : int -&gt; IntInf.int
  val <a href="#val-eulerian">eulerian</a> : int * int -&gt; IntInf.int
  val <a href="#val-harmonic">harmonic</a> : int * int -&gt; Rational.t
  val <a href="#val-bernfrac">bernFrac</a> : int -&gt; Rational.t
  val <a href="#val-bernreal">bernReal</a> : int -&gt; int -&gt; RealBall.t
  val <a href="#val-bernvec">bernVec</a> : int -&gt; Rational.t vector
  val <a href="#val-eulerfrac">eulerFrac</a> : int -&gt; IntInf.int
  val <a href="#val-eulerreal">eulerReal</a> : int -&gt; int -&gt; RealBall.t
  val <a href="#val-eulervec">eulerVec</a> : int -&gt; IntInf.int vector
  val <a href="#val-numbpart">numbPart</a> : int -&gt; IntInf.int
  val <a href="#val-partitioncount">partitionCount</a> : part_opts -&gt; int -&gt; IntInf.int
  val <a href="#val-partitions">partitions</a> : part_opts -&gt; int -&gt; int vector list
  val <a href="#val-restrictedpartitions">restrictedPartitions</a> : int * int list -&gt; int list list
  val <a href="#val-conjugatepartition">conjugatePartition</a> : int list -&gt; int list
  val <a href="#val-dominates">dominates</a> : int list * int list -&gt; bool
  val <a href="#val-ksubsets">kSubsets</a> : 'a list * int -&gt; 'a list list
  val <a href="#val-permutations">permutations</a> : 'a list -&gt; 'a list list
  val <a href="#val-derangementcount">derangementCount</a> : int -&gt; IntInf.int
  val <a href="#val-derangements">derangements</a> : int -&gt; int list list
  val <a href="#val-compositions">compositions</a> : int * int option -&gt; int list list
end
</pre>

## Partition bounds

### <a name="type-part_opts"></a>`part_opts`

```sml
type part_opts = {
  maxPart : int option,
  minPart : int option,
  maxLen : int option,
  minLen : int option
}
```

Optional constraints on integer partitions ([`partitions`](#val-partitions) / [`partitionCount`](#val-partitioncount)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-part_opts.maxpart"></a>`maxPart` | `int option` | Largest allowed part (`NONE` \= unbounded). |
| <a name="fld-part_opts.minpart"></a>`minPart` | `int option` | Smallest allowed part (`NONE` \= `1`). |
| <a name="fld-part_opts.maxlen"></a>`maxLen` | `int option` | Maximum number of parts. |
| <a name="fld-part_opts.minlen"></a>`minLen` | `int option` | Minimum number of parts. |

### <a name="val-unconstrainedpart"></a>`unconstrainedPart`

```sml
val unconstrainedPart : part_opts
```

Unconstrained partition options.

## Factorials, binomials, multinomials, Fibonacci, Stirling, Bell, Catalan, Eulerian, harmonic

### <a name="val-factorial"></a>`factorial`

```sml
val factorial : int -> IntInf.int
```

`factorial n` computes exact `n!` via binary splitting (`n >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 `Factorial`; PARI/GP [`factorial`](#val-factorial); FLINT `fmpz_fac_ui`.

### <a name="val-binomial"></a>`binomial`

```sml
val binomial : IntInf.int * int -> IntInf.int
```

`binomial (n, k)` computes exact integer binomial coefficient `C(n, k)` for any `n in Z` and `k in Z`.

**Equivalents** Magma V2.30 `Binomial`; PARI/GP [`binomial`](#val-binomial); FLINT `fmpz_bin_uiui`; Mathematica `Binomial`.

### <a name="val-binomialrow"></a>`binomialRow`

```sml
val binomialRow : int -> IntInf.int vector
```

`binomialRow n` returns `[C(n, 0), C(n, 1), ..., C(n, n)]` for `n >= 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP `binomial(n)`.

### <a name="val-multinomial"></a>`multinomial`

```sml
val multinomial : int * int list -> IntInf.int
```

`multinomial (n, ks)` computes exact `n! / (k_1! * ... * k_m!)` where `k_i >= 0` and `sum ks = n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`, any part is negative, or `sum ks <> n`.

**Equivalents** Magma V2.30 `Multinomial`; SymPy `multinomial_coefficients`.

### <a name="val-fibonacci"></a>`fibonacci`

```sml
val fibonacci : int -> IntInf.int
```

`fibonacci n` computes exact `F_n` for any signed integer `n` in `O(M(n))` fast doubling.

**Equivalents** Magma V2.30 `Fibonacci`; PARI/GP [`fibonacci`](#val-fibonacci); FLINT `fmpz_fib_ui`; Mathematica `Fibonacci`.

### <a name="val-stirling1"></a>`stirling1`

```sml
val stirling1 : int * int -> IntInf.int
```

`stirling1 (n, k)` computes the signed Stirling number of the first kind `s(n, k)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 `StirlingFirst`; PARI/GP `stirling(n, k, 1)`; FLINT `arith_stirling_number_1`.

### <a name="val-stirling1unsigned"></a>`stirling1Unsigned`

```sml
val stirling1Unsigned : int * int -> IntInf.int
```

`stirling1Unsigned (n, k)` computes the unsigned Stirling number of the first kind `c(n, k) = |s(n, k)|`.

Counts permutations of `n` elements having exactly `k` disjoint cycles.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 `StirlingFirst` (unsigned); FLINT `arith_stirling_number_1u`; SymPy `stirling(..., kind=1, signed=False)`.

### <a name="val-stirling2"></a>`stirling2`

```sml
val stirling2 : int * int -> IntInf.int
```

`stirling2 (n, k)` computes the Stirling number of the second kind `S(n, k)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 `StirlingSecond`; PARI/GP `stirling(n, k, 2)`; FLINT `arith_stirling_number_2`.

### <a name="val-bell"></a>`bell`

```sml
val bell : int -> IntInf.int
```

`bell n` computes the exact `n`\-th Bell number `B_n`, the number of set partitions of an `n`\-element set.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`, or `Budget` if `n` exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `Bell`; FLINT `arith_bell_number`; SymPy [`bell`](#val-bell).

### <a name="val-catalan"></a>`catalan`

```sml
val catalan : int -> IntInf.int
```

`catalan n` computes the exact `n`\-th Catalan number `C_n = C(2n, n) / (n + 1)` (`n >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 `Catalan`; SymPy [`catalan`](#val-catalan); Mathematica `CatalanNumber`.

### <a name="val-eulerian"></a>`eulerian`

```sml
val eulerian : int * int -> IntInf.int
```

`eulerian (n, k)` computes the first-order Eulerian number `A(n, k)` of permutations of `1..n` with `k` ascents.

Follows the convention `A(0, 0) = 1` and `A(n, k) = 0` outside `0 <= k < n` (for `n > 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 `EulerianNumber`; SymPy [`eulerian`](#val-eulerian).

### <a name="val-harmonic"></a>`harmonic`

```sml
val harmonic : int * int -> Rational.t
```

`harmonic (n, r)` computes the exact generalized harmonic number `H_n^(r) = sum_{k=1}^n 1/k^r` (`n >= 0`, `r >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or `r < 1`.

**Equivalents** PARI/GP [`harmonic`](#val-harmonic); Mathematica `HarmonicNumber`.

## Bernoulli and Euler numbers

### <a name="val-bernfrac"></a>`bernFrac`

```sml
val bernFrac : int -> Rational.t
```

`bernFrac n` returns the exact `n`\-th Bernoulli number `B_n` (`B_1 = ~1/2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`, or `Budget` if `n` exceeds budget.

**Equivalents** Magma V2.30 `BernoulliNumber`; PARI/GP `bernfrac`; FLINT `bernoulli_fmpq_ui`; Mathematica `BernoulliB`.

### <a name="val-bernreal"></a>`bernReal`

```sml
val bernReal : int -> int -> RealBall.t
```

`bernReal prec n` returns `B_n` as a certified [`RealBall.t`](../../realinf/sig/REAL_BALL.md#type-t) at `prec` bits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `prec < 1`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP `bernreal`.

### <a name="val-bernvec"></a>`bernVec`

```sml
val bernVec : int -> Rational.t vector
```

`bernVec n` returns `[B_0, B_2, B_4, ..., B_{2n}]` efficiently.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP `bernvec`.

### <a name="val-eulerfrac"></a>`eulerFrac`

```sml
val eulerFrac : int -> IntInf.int
```

`eulerFrac n` returns the exact `n`\-th Euler number `E_n` (`E_0 = 1, E_2 = ~1, E_4 = 5, ...`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 `EulerNumber`; PARI/GP `eulerfrac`; FLINT `arith_euler_number`; Mathematica `EulerE`.

### <a name="val-eulerreal"></a>`eulerReal`

```sml
val eulerReal : int -> int -> RealBall.t
```

`eulerReal prec n` returns `E_n` as a certified [`RealBall.t`](../../realinf/sig/REAL_BALL.md#type-t) at `prec` bits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `prec < 1`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP `eulerreal`.

### <a name="val-eulervec"></a>`eulerVec`

```sml
val eulerVec : int -> IntInf.int vector
```

`eulerVec n` returns `[E_0, E_2, E_4, ..., E_{2n}]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP `eulervec`.

## Integer partitions

### <a name="val-numbpart"></a>`numbPart`

```sml
val numbPart : int -> IntInf.int
```

`numbPart n` computes the exact unrestricted partition count `p(n)` via Hardy-Ramanujan-Rademacher ([`BallCalc`](../../realinf/str/BallCalc.md) \+ [`RealBall`](../../realinf/str/RealBall.md)).

**Equivalents** Magma V2.30 `NumberOfPartitions`; PARI/GP `numbpart`; FLINT `partitions_fmpz_ui`; Mathematica `PartitionsP`.

### <a name="val-partitioncount"></a>`partitionCount`

```sml
val partitionCount : part_opts -> int -> IntInf.int
```

`partitionCount opts n` counts integer partitions of `n` matching `opts` exactly without enumerating them.

Delegates to [`numbPart`](#val-numbpart) when `opts` is unconstrained, and uses exact dynamic programming otherwise.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid `opts`, or `Budget` if DP table size exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `NumberOfPartitions`; PARI/GP `numbpart`.

### <a name="val-partitions"></a>`partitions`

```sml
val partitions : part_opts -> int -> int vector list
```

`partitions opts n` enumerates all partitions of `n` matching `opts` as ascending part vectors.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid `opts`, or `Budget` if output exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `Partitions`; PARI/GP [`partitions`](#val-partitions).

### <a name="val-restrictedpartitions"></a>`restrictedPartitions`

```sml
val restrictedPartitions : int * int list -> int list list
```

`restrictedPartitions (n, allowed)` enumerates partitions of `n` using only positive parts from `allowed`.

Each partition is returned as a weakly decreasing list of positive integers. Returns `[]` for `n < 0` and `[[]]` for `n = 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any element of `allowed` is `<= 0`, or `Budget` if output exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `RestrictedPartitions`.

### <a name="val-conjugatepartition"></a>`conjugatePartition`

```sml
val conjugatePartition : int list -> int list
```

`conjugatePartition lambda` returns the conjugate (transpose) partition `lambda'` of a weakly decreasing positive partition.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any part is `<= 0` or `lambda` is not weakly decreasing.

**Equivalents** Magma V2.30 `ConjugatePartition`; SymPy `Partition.conjugate`.

### <a name="val-dominates"></a>`dominates`

```sml
val dominates : int list * int list -> bool
```

`dominates (lambda, mu)` tests dominance order `lambda >=_D mu` on weakly decreasing positive partitions.

Returns `true` iff `sum lambda = sum mu` and every prefix sum of `lambda` is `>=` the corresponding prefix sum of `mu`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if either input is not a valid weakly decreasing positive partition.

**Equivalents** Magma V2.30 `Dominates`; SymPy `Partition.dominates`.

## Subsets, permutations, derangements, and compositions

### <a name="val-ksubsets"></a>`kSubsets`

```sml
val kSubsets : 'a list * int -> 'a list list
```

`kSubsets (xs, k)` returns all `k`\-element combinations of `xs` preserving relative element order.

Returns `[]` when `k > length xs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0`, or `Budget` if `C(length xs, k)` exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `Subsets`.

### <a name="val-permutations"></a>`permutations`

```sml
val permutations : 'a list -> 'a list list
```

`permutations xs` returns all `n!` permutations of `xs` in lexicographic index order.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `(length xs)!` exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `Permutations`.

### <a name="val-derangementcount"></a>`derangementCount`

```sml
val derangementCount : int -> IntInf.int
```

`derangementCount n` computes the exact subfactorial `!n`, the number of fixed-point-free permutations of `n` elements.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`, or `Budget` if `n` exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `NumberOfDerangements`; SymPy `subfactorial`.

### <a name="val-derangements"></a>`derangements`

```sml
val derangements : int -> int list list
```

`derangements n` enumerates all fixed-point-free permutations of `[1, ..., n]` in lexicographic order.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`, or `Budget` if `!n` exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `Derangements`.

### <a name="val-compositions"></a>`compositions`

```sml
val compositions : int * int option -> int list list
```

`compositions (n, kOpt)` enumerates ordered positive-integer compositions of `n` (of exact length `k` when `SOME k`).

Returns `[[]]` for `(0, NONE)` and `(0, SOME 0)`, and `[]` when no composition exists.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or `k < 0`, or `Budget` if count exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `Compositions`; SymPy `ordered_partitions`.

---

<sub>Generated by runedoc from lib/math/nt/comb\_sig.sml; do not edit.</sub>
