# signature COMB

[Number Theory](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **COMB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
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

Exact combinatorics: factorials, binomials, Fibonacci, Stirling numbers,
harmonic numbers, Bernoulli and Euler numbers, and integer partitions.

**Equivalents** PARI/GP [`factorial`](#val-factorial), [`binomial`](#val-binomial), [`fibonacci`](#val-fibonacci), `stirling`,
[`harmonic`](#val-harmonic), `bernfrac`, `bernreal`, `bernvec`, `eulerfrac`, `eulerreal`,
`eulervec`, `numbpart`, [`partitions`](#val-partitions); FLINT `partitions.h`, `bernoulli.h`;
SymPy `combinatorics`; Mathematica `PartitionsP`, `BernoulliB`, `EulerE`.

## Contents

[Partition bounds](#partition-bounds) &middot;
[Factorials, binomials, Fibonacci, Stirling, harmonic](#factorials-binomials-fibonacci-stirling-harmonic) &middot;
[Bernoulli and Euler numbers](#bernoulli-and-euler-numbers) &middot;
[Integer partitions](#integer-partitions)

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
  val <a href="#val-fibonacci">fibonacci</a> : int -&gt; IntInf.int
  val <a href="#val-stirling1">stirling1</a> : int * int -&gt; IntInf.int
  val <a href="#val-stirling2">stirling2</a> : int * int -&gt; IntInf.int
  val <a href="#val-harmonic">harmonic</a> : int * int -&gt; Rational.t
  val <a href="#val-bernfrac">bernFrac</a> : int -&gt; Rational.t
  val <a href="#val-bernreal">bernReal</a> : int -&gt; int -&gt; RealBall.t
  val <a href="#val-bernvec">bernVec</a> : int -&gt; Rational.t vector
  val <a href="#val-eulerfrac">eulerFrac</a> : int -&gt; IntInf.int
  val <a href="#val-eulerreal">eulerReal</a> : int -&gt; int -&gt; RealBall.t
  val <a href="#val-eulervec">eulerVec</a> : int -&gt; IntInf.int vector
  val <a href="#val-numbpart">numbPart</a> : int -&gt; IntInf.int
  val <a href="#val-partitions">partitions</a> : part_opts -&gt; int -&gt; int vector list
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

Optional constraints on integer partitions ([`partitions`](#val-partitions) / `forPart`).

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

## Factorials, binomials, Fibonacci, Stirling, harmonic

### <a name="val-factorial"></a>`factorial`

```sml
val factorial : int -> IntInf.int
```

`factorial n` computes exact `n!` via binary splitting (`n >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** PARI/GP [`factorial`](#val-factorial); FLINT `fmpz_fac_ui`.

### <a name="val-binomial"></a>`binomial`

```sml
val binomial : IntInf.int * int -> IntInf.int
```

`binomial (n, k)` computes exact integer binomial coefficient `C(n, k)` for any `n in Z` and `k in Z`.

**Equivalents** PARI/GP [`binomial`](#val-binomial); FLINT `fmpz_bin_uiui`; Mathematica `Binomial`.

### <a name="val-binomialrow"></a>`binomialRow`

```sml
val binomialRow : int -> IntInf.int vector
```

`binomialRow n` returns `[C(n, 0), C(n, 1), ..., C(n, n)]` for `n >= 0`.

**Equivalents** PARI/GP `binomial(n)`.

### <a name="val-fibonacci"></a>`fibonacci`

```sml
val fibonacci : int -> IntInf.int
```

`fibonacci n` computes exact `F_n` for any signed integer `n` in `O(M(n))` fast doubling.

**Equivalents** PARI/GP [`fibonacci`](#val-fibonacci); FLINT `fmpz_fib_ui`; Mathematica `Fibonacci`.

### <a name="val-stirling1"></a>`stirling1`

```sml
val stirling1 : int * int -> IntInf.int
```

`stirling1 (n, k)` computes the signed Stirling number of the first kind `s(n, k)`.

**Equivalents** PARI/GP `stirling(n, k, 1)`; FLINT `arith_stirling_number_1`.

### <a name="val-stirling2"></a>`stirling2`

```sml
val stirling2 : int * int -> IntInf.int
```

`stirling2 (n, k)` computes the Stirling number of the second kind `S(n, k)`.

**Equivalents** PARI/GP `stirling(n, k, 2)`; FLINT `arith_stirling_number_2`.

### <a name="val-harmonic"></a>`harmonic`

```sml
val harmonic : int * int -> Rational.t
```

`harmonic (n, r)` computes the exact generalized harmonic number `H_n^(r) = sum_{k=1}^n 1/k^r` (`n >= 0`, `r >= 1`).

**Equivalents** PARI/GP [`harmonic`](#val-harmonic); Mathematica `HarmonicNumber`.

## Bernoulli and Euler numbers

### <a name="val-bernfrac"></a>`bernFrac`

```sml
val bernFrac : int -> Rational.t
```

`bernFrac n` returns the exact `n`\-th Bernoulli number `B_n` (`B_1 = ~1/2`).

**Equivalents** PARI/GP `bernfrac`; FLINT `bernoulli_fmpq_ui`; Mathematica `BernoulliB`.

### <a name="val-bernreal"></a>`bernReal`

```sml
val bernReal : int -> int -> RealBall.t
```

`bernReal prec n` returns `B_n` as a certified [`RealBall.t`](../../realinf/sig/REAL_BALL.md#type-t) at `prec` bits.

**Equivalents** PARI/GP `bernreal`.

### <a name="val-bernvec"></a>`bernVec`

```sml
val bernVec : int -> Rational.t vector
```

`bernVec n` returns `[B_0, B_2, B_4, ..., B_{2n}]` efficiently.

**Equivalents** PARI/GP `bernvec`.

### <a name="val-eulerfrac"></a>`eulerFrac`

```sml
val eulerFrac : int -> IntInf.int
```

`eulerFrac n` returns the exact `n`\-th Euler number `E_n` (`E_0 = 1, E_2 = ~1, E_4 = 5, ...`).

**Equivalents** PARI/GP `eulerfrac`; FLINT `arith_euler_number`; Mathematica `EulerE`.

### <a name="val-eulerreal"></a>`eulerReal`

```sml
val eulerReal : int -> int -> RealBall.t
```

`eulerReal prec n` returns `E_n` as a certified [`RealBall.t`](../../realinf/sig/REAL_BALL.md#type-t) at `prec` bits.

**Equivalents** PARI/GP `eulerreal`.

### <a name="val-eulervec"></a>`eulerVec`

```sml
val eulerVec : int -> IntInf.int vector
```

`eulerVec n` returns `[E_0, E_2, E_4, ..., E_{2n}]`.

**Equivalents** PARI/GP `eulervec`.

## Integer partitions

### <a name="val-numbpart"></a>`numbPart`

```sml
val numbPart : int -> IntInf.int
```

`numbPart n` computes the exact unrestricted partition count `p(n)` via Hardy-Ramanujan-Rademacher ([`BallCalc`](../../realinf/str/BallCalc.md) \+ [`RealBall`](../../realinf/str/RealBall.md)).

**Equivalents** PARI/GP `numbpart`; FLINT `partitions_fmpz_ui`; Mathematica `PartitionsP`.

### <a name="val-partitions"></a>`partitions`

```sml
val partitions : part_opts -> int -> int vector list
```

`partitions opts n` enumerates all partitions of `n` matching `opts` as ascending part vectors.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if output exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** PARI/GP [`partitions`](#val-partitions).

---

<sub>Generated by runedoc from lib/math/nt/comb\_sig.sml; do not edit.</sub>
