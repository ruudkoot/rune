# signature FACTOR_INT

[Number Theory](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **FACTOR_INT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/math/nt/factor\_int\_sig.sml](../../../../../lib/math/nt/factor_int_sig.sml) |

## Synopsis

```sml
signature FACTOR_INT
structure FactorInt :> FACTOR_INT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FactorInt`](../str/FactorInt.md) |  | [lib/math/nt/factor\_int.sml](../../../../../lib/math/nt/factor_int.sml) |

Multi-stage arbitrary-precision integer factorization (trial division,
Pollard rho/Brent, Shanks SQUFOF, Lenstra ECM, and MPQS), fast Lehmer/
half-GCD arithmetic, and divisor enumeration with explicit proof provenance.

**Equivalents** PARI/GP `factorint`, `factorback`, [`divisors`](#val-divisors),
`divisorslenstra`, [`gcd`](#val-gcd), `gcdext`, `bezout`, `halfgcd`, [`lcm`](#val-lcm), `divrem`,
`addprimes`, `removeprimes`; FLINT `fmpz_factor`, `qsieve`; SageMath
[`factor`](#val-factor); SymPy `factorint`.

## Contents

[Types](#types) &middot;
[Integer factorization](#integer-factorization) &middot;
[Divisors and GCD / half-GCD](#divisors-and-gcd--half-gcd)

## Interface

<pre>
signature FACTOR_INT =
sig
  type <a href="#type-opts">opts</a> = {
    <a href="#fld-opts.prove">prove</a> : bool,
    <a href="#fld-opts.triallimit">trialLimit</a> : IntInf.int option,
    <a href="#fld-opts.extraprimes">extraPrimes</a> : IntInf.int list,
    <a href="#fld-opts.budget">budget</a> : MathBudget.t
  }
  type <a href="#type-factorization">factorization</a> = {
    <a href="#fld-factorization.sign">sign</a> : int,
    <a href="#fld-factorization.factors">factors</a> : (IntInf.int * int) list,
    <a href="#fld-factorization.provenance">provenance</a> : MathError.provenance
  }
  val <a href="#val-defaultopts">defaultOpts</a> : opts
  val <a href="#val-factor">factor</a> : opts -&gt; IntInf.int -&gt; factorization
  val <a href="#val-factorint">factorInt</a> : IntInf.int -&gt; factorization
  val <a href="#val-factorintproven">factorIntProven</a> : IntInf.int -&gt; factorization
  val <a href="#val-factorrational">factorRational</a> : opts -&gt; Rational.t -&gt; {<a href="#fld-factorrational.sign">sign</a> : int, <a href="#fld-factorrational.factors">factors</a> : (IntInf.int * int) list, <a href="#fld-factorrational.provenance">provenance</a> : MathError.provenance}
  val <a href="#val-factorback">factorBack</a> : factorization -&gt; IntInf.int
  val <a href="#val-factorbacklist">factorBackList</a> : (IntInf.int * int) list * IntInf.int option -&gt; IntInf.int
  val <a href="#val-divisors">divisors</a> : IntInf.int -&gt; IntInf.int vector
  val <a href="#val-divisorsfactored">divisorsFactored</a> : IntInf.int -&gt; (IntInf.int * factorization) vector
  val <a href="#val-divisorslenstra">divisorsLenstra</a> : IntInf.int * IntInf.int * IntInf.int -&gt; IntInf.int list
  val <a href="#val-gcd">gcd</a> : IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-gcdext">gcdExt</a> : IntInf.int * IntInf.int -&gt; {<a href="#fld-gcdext.g">g</a> : IntInf.int, <a href="#fld-gcdext.u">u</a> : IntInf.int, <a href="#fld-gcdext.v">v</a> : IntInf.int}
  val <a href="#val-halfgcd">halfGcd</a> : IntInf.int * IntInf.int -&gt; {<a href="#fld-halfgcd.m00">m00</a> : IntInf.int, <a href="#fld-halfgcd.m01">m01</a> : IntInf.int, <a href="#fld-halfgcd.m10">m10</a> : IntInf.int, <a href="#fld-halfgcd.m11">m11</a> : IntInf.int, <a href="#fld-halfgcd.a">a</a> : IntInf.int, <a href="#fld-halfgcd.b">b</a> : IntInf.int}
  val <a href="#val-lcm">lcm</a> : IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-divrem">divRem</a> : IntInf.int * IntInf.int -&gt; IntInf.int * IntInf.int
end
</pre>

## Types

### <a name="type-opts"></a>`opts`

```sml
type opts = {
  prove : bool,
  trialLimit : IntInf.int option,
  extraPrimes : IntInf.int list,
  budget : MathBudget.t
}
```

Explicit factorization options replacing PARI's global `factor_proven`, `factorlimit`, and `addprimes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opts.prove"></a>`prove` | `bool` | If `true`, prove every prime factor unconditionally (`Proven`). |
| <a name="fld-opts.triallimit"></a>`trialLimit` | `IntInf.int option` | Optional partial trial-division bound (`NONE` \= complete factorization). |
| <a name="fld-opts.extraprimes"></a>`extraPrimes` | `IntInf.int list` | Explicit auxiliary primes tested before general factoring (replaces `addprimes`). |
| <a name="fld-opts.budget"></a>`budget` | `MathBudget.t` | Work budget capping ECM/MPQS effort. |

### <a name="type-factorization"></a>`factorization`

```sml
type factorization = {
  sign : int,
  factors : (IntInf.int * int) list,
  provenance : MathError.provenance
}
```

Canonical prime-power factorization of a nonzero integer `n = sign * prod p_i^e_i`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-factorization.sign"></a>`sign` | `int` | `1` for positive, `~1` for negative, `0` for zero. |
| <a name="fld-factorization.factors"></a>`factors` | `(IntInf.int * int) list` | Strictly ascending `(prime, positiveExponent)` pairs. |
| <a name="fld-factorization.provenance"></a>`provenance` | `MathError.provenance` | `Proven` iff every factor passed unconditional primality proof. |

### <a name="val-defaultopts"></a>`defaultOpts`

```sml
val defaultOpts : opts
```

Default options: complete factorization with BPSW primality (`prove = false`) and [`MathBudget.default`](../../../math/algebra/sig/MATH_BUDGET.md#val-default).

## Integer factorization

### <a name="val-factor"></a>`factor`

```sml
val factor : opts -> IntInf.int -> factorization
```

`factor opts n` factors `n` into canonical prime powers according to `opts`.

**Equivalents** PARI/GP `factorint`; FLINT `fmpz_factor`; Mathematica `FactorInteger`; SymPy `factorint`.

### <a name="val-factorint"></a>`factorInt`

```sml
val factorInt : IntInf.int -> factorization
```

`factorInt n` factors `n` completely using [`defaultOpts`](#val-defaultopts).

**Equivalents** PARI/GP `factorint(n)`.

### <a name="val-factorintproven"></a>`factorIntProven`

```sml
val factorIntProven : IntInf.int -> factorization
```

`factorIntProven n` factors `n` completely with unconditional primality proofs on every factor.

**Equivalents** PARI/GP `factorint` with `factor_proven = 1`.

### <a name="val-factorrational"></a>`factorRational`

```sml
val factorRational : opts -> Rational.t -> {sign : int, factors : (IntInf.int * int) list, provenance : MathError.provenance}
```

`factorRational opts r` factors nonzero rational `r` into signed prime powers (negative exponents for denominator primes).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `Rational.isZero r`.

**Equivalents** PARI/GP `factor(p/q)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-factorrational.sign"></a>`sign` | `int` |  |
| <a name="fld-factorrational.factors"></a>`factors` | `(IntInf.int * int) list` |  |
| <a name="fld-factorrational.provenance"></a>`provenance` | `MathError.provenance` |  |

### <a name="val-factorback"></a>`factorBack`

```sml
val factorBack : factorization -> IntInf.int
```

`factorBack f` multiplies `sign * prod p^e` back into an exact [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int).

**Equivalents** PARI/GP `factorback`.

### <a name="val-factorbacklist"></a>`factorBackList`

```sml
val factorBackList : (IntInf.int * int) list * IntInf.int option -> IntInf.int
```

`factorBackList (pairs, modOpt)` multiplies `prod b_i^e_i` (optionally reduced modulo `m`).

**Equivalents** PARI/GP `factorback(fa, nf_or_mod)`.

## Divisors and GCD / half-GCD

### <a name="val-divisors"></a>`divisors`

```sml
val divisors : IntInf.int -> IntInf.int vector
```

`divisors n` returns all positive divisors of `|n|` in ascending order.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n = 0`.

**Equivalents** PARI/GP [`divisors`](#val-divisors); SymPy [`divisors`](#val-divisors); Mathematica `Divisors`.

### <a name="val-divisorsfactored"></a>`divisorsFactored`

```sml
val divisorsFactored : IntInf.int -> (IntInf.int * factorization) vector
```

`divisorsFactored n` returns each positive divisor of `|n|` paired with its prime factorization.

### <a name="val-divisorslenstra"></a>`divisorsLenstra`

```sml
val divisorsLenstra : IntInf.int * IntInf.int * IntInf.int -> IntInf.int list
```

`divisorsLenstra (n, r, s)` returns all divisors `d` of `n` satisfying `d = r (mod s)` with `s > n^(1/3)` via Coppersmith/Lenstra.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `s <= 0` or `n <= 0`.

**Equivalents** PARI/GP `divisorslenstra`.

### <a name="val-gcd"></a>`gcd`

```sml
val gcd : IntInf.int * IntInf.int -> IntInf.int
```

`gcd (a, b)` computes the non-negative greatest common divisor of `a` and `b` via Lehmer/binary GCD.

**Equivalents** PARI/GP [`gcd`](#val-gcd); FLINT `fmpz_gcd`.

### <a name="val-gcdext"></a>`gcdExt`

```sml
val gcdExt : IntInf.int * IntInf.int -> {g : IntInf.int, u : IntInf.int, v : IntInf.int}
```

`gcdExt (a, b)` returns `{g, u, v}` satisfying `u * a + v * b = g = gcd (a, b)`.

**Equivalents** PARI/GP `gcdext`, `bezout`; FLINT `fmpz_xgcd`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gcdext.g"></a>`g` | `IntInf.int` |  |
| <a name="fld-gcdext.u"></a>`u` | `IntInf.int` |  |
| <a name="fld-gcdext.v"></a>`v` | `IntInf.int` |  |

### <a name="val-halfgcd"></a>`halfGcd`

```sml
val halfGcd : IntInf.int * IntInf.int -> {m00 : IntInf.int, m01 : IntInf.int, m10 : IntInf.int, m11 : IntInf.int, a : IntInf.int, b : IntInf.int}
```

`halfGcd (a, b)` performs one Lehmer/Schonhage half-GCD step returning the `2x2` unimodular matrix `M` and reduced pair `(a', b')`.

**Equivalents** PARI/GP `halfgcd`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halfgcd.m00"></a>`m00` | `IntInf.int` |  |
| <a name="fld-halfgcd.m01"></a>`m01` | `IntInf.int` |  |
| <a name="fld-halfgcd.m10"></a>`m10` | `IntInf.int` |  |
| <a name="fld-halfgcd.m11"></a>`m11` | `IntInf.int` |  |
| <a name="fld-halfgcd.a"></a>`a` | `IntInf.int` |  |
| <a name="fld-halfgcd.b"></a>`b` | `IntInf.int` |  |

### <a name="val-lcm"></a>`lcm`

```sml
val lcm : IntInf.int * IntInf.int -> IntInf.int
```

`lcm (a, b)` computes the non-negative least common multiple of `a` and `b`.

**Equivalents** PARI/GP [`lcm`](#val-lcm); FLINT `fmpz_lcm`.

### <a name="val-divrem"></a>`divRem`

```sml
val divRem : IntInf.int * IntInf.int -> IntInf.int * IntInf.int
```

`divRem (a, b)` returns Euclidean quotient and remainder `(q, r)` matching PARI's `divrem`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `b = 0`.

**Equivalents** PARI/GP `divrem`.

---

<sub>Generated by runedoc from lib/math/nt/factor\_int\_sig.sml; do not edit.</sub>
