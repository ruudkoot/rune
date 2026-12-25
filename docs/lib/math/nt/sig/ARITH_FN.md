# signature ARITH_FN

[Number Theory](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **ARITH_FN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/math/nt/arith\_fn\_sig.sml](../../../../../lib/math/nt/arith_fn_sig.sml) |

## Synopsis

```sml
signature ARITH_FN
structure ArithFn :> ARITH_FN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ArithFn`](../str/ArithFn.md) |  | [lib/math/nt/arith\_fn.sml](../../../../../lib/math/nt/arith_fn.sml) |

Classical multiplicative arithmetic functions, quadratic/Hilbert symbols,
Dedekind sums, Ramanujan tau, finite Dirichlet series arithmetic, rational
continued fractions, and shared exact integer LLL lattice reduction.

**Equivalents** PARI/GP `eulerphi`, [`moebius`](#val-moebius), [`sigma`](#val-sigma), `numdiv`, [`omega`](#val-omega),
`bigomega`, [`core`](#val-core), `coredisc`, `isfundamental`, `issquarefree`,
`ispowerful`, `istotient`, [`kronecker`](#val-kronecker), [`hilbert`](#val-hilbert), `sumdedekind`,
`ramanujantau`, `dirmul`, `dirdiv`, `direuler`, `dirpowers`,
`dirpowerssum`, `sumdiv`, `sumdivmult`, `contfrac`, `contfracpnqn`,
`qflll`, `qflllgram`; FLINT `arith.h`, `fmpz_lll.h`; SymPy `ntheory`.

## Contents

[Classical arithmetic functions](#classical-arithmetic-functions) &middot;
[Quadratic reciprocity, Hilbert symbol, Dedekind sums, Ramanujan tau](#quadratic-reciprocity-hilbert-symbol-dedekind-sums-ramanujan-tau) &middot;
[Divisor sums and Dirichlet series](#divisor-sums-and-dirichlet-series) &middot;
[Rational continued fractions](#rational-continued-fractions) &middot;
[Exact integer LLL lattice reduction](#exact-integer-lll-lattice-reduction)

## Interface

<pre>
signature ARITH_FN =
sig
  val <a href="#val-eulerphi">eulerPhi</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-istotient">isTotient</a> : IntInf.int -&gt; IntInf.int option
  val <a href="#val-moebius">moebius</a> : IntInf.int -&gt; int
  val <a href="#val-sigma">sigma</a> : IntInf.int * int -&gt; IntInf.int
  val <a href="#val-numdiv">numDiv</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-omega">omega</a> : IntInf.int -&gt; int
  val <a href="#val-bigomega">bigOmega</a> : IntInf.int -&gt; int
  val <a href="#val-core">core</a> : IntInf.int -&gt; IntInf.int * IntInf.int
  val <a href="#val-coredisc">coreDisc</a> : IntInf.int -&gt; IntInf.int * IntInf.int
  val <a href="#val-isfundamental">isFundamental</a> : IntInf.int -&gt; bool
  val <a href="#val-issquarefree">isSquareFree</a> : IntInf.int -&gt; bool
  val <a href="#val-ispowerful">isPowerful</a> : IntInf.int -&gt; bool
  val <a href="#val-kronecker">kronecker</a> : IntInf.int * IntInf.int -&gt; int
  val <a href="#val-hilbert">hilbert</a> : Rational.t * Rational.t * IntInf.int option -&gt; int
  val <a href="#val-sumdedekind">sumDedekind</a> : IntInf.int * IntInf.int -&gt; Rational.t
  val <a href="#val-ramanujantau">ramanujanTau</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-sumdiv">sumDiv</a> : 'a RingCtx.ring_ctx -&gt; IntInf.int * (IntInf.int -&gt; 'a) -&gt; 'a
  val <a href="#val-sumdivmult">sumDivMult</a> : 'a RingCtx.ring_ctx -&gt; IntInf.int * (IntInf.int * int -&gt; 'a) -&gt; 'a
  val <a href="#val-dirmul">dirMul</a> : 'a RingCtx.ring_ctx -&gt; 'a vector * 'a vector -&gt; 'a vector
  val <a href="#val-dirdiv">dirDiv</a> : 'a RingCtx.ring_ctx -&gt; 'a vector * 'a vector -&gt; 'a vector
  val <a href="#val-direuler">dirEuler</a> : 'a RingCtx.ring_ctx -&gt; (IntInf.int -&gt; 'a vector) * int -&gt; 'a vector
  val <a href="#val-dirpowers">dirPowers</a> : int -&gt; int * ComplexBall.t -&gt; ComplexBall.t vector
  val <a href="#val-dirpowerssum">dirPowersSum</a> : int -&gt; int * ComplexBall.t * (IntInf.int -&gt; ComplexBall.t) option -&gt; ComplexBall.t
  val <a href="#val-contfracrat">contFracRat</a> : Rational.t -&gt; IntInf.int list
  val <a href="#val-contfracpnqn">contFracPnqn</a> : IntInf.int list * bool -&gt; (IntInf.int * IntInf.int) list
  val <a href="#val-integrallll">integralLll</a> : {<a href="#fld-integrallll.delta">delta</a> : Rational.t} -&gt; IntInf.int list list -&gt; IntInf.int array array * IntInf.int array
  val <a href="#val-lllgramcore">lllGramCore</a> : {<a href="#fld-lllgramcore.delta">delta</a> : Rational.t} -&gt; IntInf.int array array -&gt; {
    u : IntInf.int array array,
    d : IntInf.int array,
    lam : IntInf.int array array,
    zeroCount : int
  }
end
</pre>

## Classical arithmetic functions

### <a name="val-eulerphi"></a>`eulerPhi`

```sml
val eulerPhi : IntInf.int -> IntInf.int
```

`eulerPhi n` computes Euler's totient function `phi(|n|)`.

**Equivalents** PARI/GP `eulerphi`; FLINT `fmpz_euler_phi`; Mathematica `EulerPhi`; SymPy `totient`.

### <a name="val-istotient"></a>`isTotient`

```sml
val isTotient : IntInf.int -> IntInf.int option
```

`isTotient n` returns `SOME k` if `eulerPhi k = n`, or `NONE` if `n` is a nontotient.

**Equivalents** PARI/GP `istotient`.

### <a name="val-moebius"></a>`moebius`

```sml
val moebius : IntInf.int -> int
```

`moebius n` returns the Mobius function `mu(n)` in `{~1, 0, 1}`.

**Equivalents** PARI/GP [`moebius`](#val-moebius); FLINT `fmpz_moebius_mu`; Mathematica `MoebiusMu`; SymPy `mobius`.

### <a name="val-sigma"></a>`sigma`

```sml
val sigma : IntInf.int * int -> IntInf.int
```

`sigma (n, k)` returns the sum of `k`\-th powers of positive divisors `sigma_k(n)` (`k >= 0`).

**Equivalents** PARI/GP [`sigma`](#val-sigma); FLINT `fmpz_divisor_sigma`; Mathematica `DivisorSigma`.

### <a name="val-numdiv"></a>`numDiv`

```sml
val numDiv : IntInf.int -> IntInf.int
```

`numDiv n` returns the number of positive divisors `d(n) = sigma_0(n)`.

**Equivalents** PARI/GP `numdiv`; Mathematica `DivisorSigma[0, n]`.

### <a name="val-omega"></a>`omega`

```sml
val omega : IntInf.int -> int
```

`omega n` returns the number of distinct prime factors of `n`.

**Equivalents** PARI/GP [`omega`](#val-omega); Mathematica `PrimeNu`.

### <a name="val-bigomega"></a>`bigOmega`

```sml
val bigOmega : IntInf.int -> int
```

`bigOmega n` returns the number of prime factors of `n` counted with multiplicity.

**Equivalents** PARI/GP `bigomega`; Mathematica `PrimeOmega`.

### <a name="val-core"></a>`core`

```sml
val core : IntInf.int -> IntInf.int * IntInf.int
```

`core n` returns `(c, f)` with `n = c * f^2` where `c` is squarefree (`f >= 0`).

**Equivalents** PARI/GP [`core`](#val-core); SageMath `squarefree_part`.

### <a name="val-coredisc"></a>`coreDisc`

```sml
val coreDisc : IntInf.int -> IntInf.int * IntInf.int
```

`coreDisc n` returns `(d, f)` with `n = d * f^2` where `d` is a fundamental discriminant (or `1`).

**Equivalents** PARI/GP `coredisc`; SageMath `fundamental_discriminant`.

### <a name="val-isfundamental"></a>`isFundamental`

```sml
val isFundamental : IntInf.int -> bool
```

`isFundamental d` returns `true` iff `d` is a fundamental discriminant (`d = 1` or field discriminant of a quadratic field).

**Equivalents** PARI/GP `isfundamental`; SageMath `is_fundamental_discriminant`.

### <a name="val-issquarefree"></a>`isSquareFree`

```sml
val isSquareFree : IntInf.int -> bool
```

`isSquareFree n` returns `true` iff `n <> 0` and no square prime divides `n`.

**Equivalents** PARI/GP `issquarefree`.

### <a name="val-ispowerful"></a>`isPowerful`

```sml
val isPowerful : IntInf.int -> bool
```

`isPowerful n` returns `true` iff every prime factor of `n` divides `n` at least twice.

**Equivalents** PARI/GP `ispowerful`.

## Quadratic reciprocity, Hilbert symbol, Dedekind sums, Ramanujan tau

### <a name="val-kronecker"></a>`kronecker`

```sml
val kronecker : IntInf.int * IntInf.int -> int
```

`kronecker (a, b)` computes the Kronecker-Jacobi-Legendre symbol `(a / b)` in `{~1, 0, 1}`.

**Equivalents** PARI/GP [`kronecker`](#val-kronecker); FLINT `fmpz_jacobi`; SageMath `kronecker_symbol`.

### <a name="val-hilbert"></a>`hilbert`

```sml
val hilbert : Rational.t * Rational.t * IntInf.int option -> int
```

`hilbert (a, b, pOpt)` computes the local Hilbert symbol `(a, b)_p` in `{~1, 1}` (`NONE` \= real archimedean place `oo`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a = 0`, `b = 0`, or `p` is not prime.

**Equivalents** PARI/GP [`hilbert`](#val-hilbert); SageMath `hilbert_symbol`.

### <a name="val-sumdedekind"></a>`sumDedekind`

```sml
val sumDedekind : IntInf.int * IntInf.int -> Rational.t
```

`sumDedekind (h, k)` computes the exact Dedekind sum `s(h, k)` for `k > 0`, `gcd (h, k) = 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k <= 0` or `gcd (h, k) <> 1`.

**Equivalents** PARI/GP `sumdedekind`; FLINT `arith_dedekind_sum`; Mathematica `DedekindSum`.

### <a name="val-ramanujantau"></a>`ramanujanTau`

```sml
val ramanujanTau : IntInf.int -> IntInf.int
```

`ramanujanTau n` computes Ramanujan's tau function `tau(n)` (coefficient of `q^n` in `Delta(q)`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** PARI/GP `ramanujantau`; FLINT `arith_ramanujan_tau`; Mathematica `RamanujanTau`.

## Divisor sums and Dirichlet series

### <a name="val-sumdiv"></a>`sumDiv`

```sml
val sumDiv : 'a RingCtx.ring_ctx -> IntInf.int * (IntInf.int -> 'a) -> 'a
```

`sumDiv ctx (n, f)` computes `sum_{d | n} f(d)` in ring context `ctx`.

**Equivalents** PARI/GP `sumdiv`.

### <a name="val-sumdivmult"></a>`sumDivMult`

```sml
val sumDivMult : 'a RingCtx.ring_ctx -> IntInf.int * (IntInf.int * int -> 'a) -> 'a
```

`sumDivMult ctx (n, f)` computes `sum_{d | n} f(d)` exploiting multiplicativity of `f` on prime powers.

**Equivalents** PARI/GP `sumdivmult`.

### <a name="val-dirmul"></a>`dirMul`

```sml
val dirMul : 'a RingCtx.ring_ctx -> 'a vector * 'a vector -> 'a vector
```

`dirMul ctx (a, b)` computes the Dirichlet convolution `(a * b)(n) = sum_{d | n} a(d) b(n/d)` on 1-based coefficient vectors.

**Equivalents** PARI/GP `dirmul`.

### <a name="val-dirdiv"></a>`dirDiv`

```sml
val dirDiv : 'a RingCtx.ring_ctx -> 'a vector * 'a vector -> 'a vector
```

`dirDiv ctx (a, b)` computes the Dirichlet quotient `a / b` (requires `b(1)` invertible in `ctx`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `b(1)` is not invertible.

**Equivalents** PARI/GP `dirdiv`.

### <a name="val-direuler"></a>`dirEuler`

```sml
val dirEuler : 'a RingCtx.ring_ctx -> (IntInf.int -> 'a vector) * int -> 'a vector
```

`dirEuler ctx (localFactor, maxN)` expands an Euler product `prod_{p <= maxN} F_p(p^(-s))^(-1)` up to `maxN`.

**Equivalents** PARI/GP `direuler`.

### <a name="val-dirpowers"></a>`dirPowers`

```sml
val dirPowers : int -> int * ComplexBall.t -> ComplexBall.t vector
```

`dirPowers prec (n, s)` returns `[1^s, 2^s, ..., n^s]` as [`ComplexBall.t`](../../realinf/sig/COMPLEX_BALL.md#type-t) values.

**Equivalents** PARI/GP `dirpowers`.

### <a name="val-dirpowerssum"></a>`dirPowersSum`

```sml
val dirPowersSum : int -> int * ComplexBall.t * (IntInf.int -> ComplexBall.t) option -> ComplexBall.t
```

`dirPowersSum prec (n, s, fOpt)` computes `sum_{k=1}^n f(k) k^s` (`fOpt = NONE` means `f(k) = 1`).

**Equivalents** PARI/GP `dirpowerssum`.

## Rational continued fractions

### <a name="val-contfracrat"></a>`contFracRat`

```sml
val contFracRat : Rational.t -> IntInf.int list
```

`contFracRat r` returns the exact canonical finite simple continued fraction `[a_0, a_1, ..., a_k]` of rational `r`.

**Equivalents** PARI/GP `contfrac`.

### <a name="val-contfracpnqn"></a>`contFracPnqn`

```sml
val contFracPnqn : IntInf.int list * bool -> (IntInf.int * IntInf.int) list
```

`contFracPnqn (terms, keepAll)` computes convergents `(p_k, q_k)` from partial quotients `terms`.

**Equivalents** PARI/GP `contfracpnqn`.

## Exact integer LLL lattice reduction

### <a name="val-integrallll"></a>`integralLll`

```sml
val integralLll : {delta : Rational.t} -> IntInf.int list list -> IntInf.int array array * IntInf.int array
```

`integralLll {delta} rows` applies exact Cohen/de Weger `delta`\-LLL to integer row vectors, returning `(reducedRows, exactD)` with `||b_i^*||^2 = d[i+1]/d[i]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `delta` is not in `(1/4, 1]` or `DimensionMismatch` if rows have unequal lengths.

**Equivalents** PARI/GP `qflll`; FLINT `fmpz_lll`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-integrallll.delta"></a>`delta` | `Rational.t` |  |

### <a name="val-lllgramcore"></a>`lllGramCore`

```sml
val lllGramCore : {delta : Rational.t} -> IntInf.int array array -> {
  u : IntInf.int array array,
  d : IntInf.int array,
  lam : IntInf.int array array,
  zeroCount : int
}
```

`lllGramCore {delta} gram` runs exact integral MLLL on a symmetric PSD Gram matrix, returning transform `u` and orthogonalization metadata.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `gram` is not square or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `delta` is not in `(1/4, 1]`, asymmetric, or non-PSD.

**Equivalents** PARI/GP `qflllgram`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lllgramcore.delta"></a>`delta` | `Rational.t` |  |

---

<sub>Generated by runedoc from lib/math/nt/arith\_fn\_sig.sml; do not edit.</sub>
