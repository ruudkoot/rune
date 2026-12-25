# signature PRIME

[Number Theory](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **PRIME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/math/nt/prime\_sig.sml](../../../../../lib/math/nt/prime_sig.sml) |

## Synopsis

```sml
signature PRIME
structure Prime :> PRIME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Prime`](../str/Prime.md) |  | [lib/math/nt/prime.sml](../../../../../lib/math/nt/prime.sml) |

Prime generation, sieves, primality testing (BPSW, APR-CL, ECPP),
independently verifiable primality certificates, and prime counting.

**Equivalents** PARI/GP `isprime`, `ispseudoprime`, `isprimepower`,
`ispseudoprimepower`, `primecert`, `primecertisvalid`, `primecertexport`,
`prime`, `primes`, `nextprime`, `precprime`, `primepi`, `randomprime`,
`primeisregular`; FLINT `n_is_prime`, `fmpz_is_probabprime`, `aprcl`;
SageMath `is_prime`, `next_prime`, `prime_pi`; SymPy `isprime`, `primepi`.

## Contents

[Types](#types) &middot;
[Primality testing and unconditional certificates](#primality-testing-and-unconditional-certificates) &middot;
[Prime enumeration and counting](#prime-enumeration-and-counting) &middot;
[Modular square roots](#modular-square-roots)

## Interface

<pre>
signature PRIME =
sig
  type <a href="#type-cert">cert</a>
  datatype <a href="#type-cert_format">cert_format</a> =
      <a href="#con-certpari">CertPari</a>
    | <a href="#con-certprimo">CertPrimo</a>
    | <a href="#con-certjson">CertJson</a>
  val <a href="#val-ispseudoprime">isPseudoPrime</a> : IntInf.int -&gt; bool
  val <a href="#val-ispseudoprimepower">isPseudoPrimePower</a> : IntInf.int -&gt; (IntInf.int * int) option
  val <a href="#val-isprime">isPrime</a> : IntInf.int -&gt; bool
  val <a href="#val-isprimepower">isPrimePower</a> : IntInf.int -&gt; (IntInf.int * int) option
  val <a href="#val-proveprime">provePrime</a> : IntInf.int -&gt; cert option
  val <a href="#val-verifycert">verifyCert</a> : cert -&gt; bool
  val <a href="#val-certifiedprime">certifiedPrime</a> : cert -&gt; IntInf.int
  val <a href="#val-exportcert">exportCert</a> : cert_format * cert -&gt; string
  val <a href="#val-nextprime">nextPrime</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-precprime">precPrime</a> : IntInf.int -&gt; IntInf.int option
  val <a href="#val-nthprime">nthPrime</a> : int -&gt; IntInf.int
  val <a href="#val-firstprimes">firstPrimes</a> : int -&gt; IntInf.int vector
  val <a href="#val-primesinrange">primesInRange</a> : IntInf.int * IntInf.int -&gt; IntInf.int vector
  val <a href="#val-primepi">primePi</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-randomprime">randomPrime</a> : Random.gen * IntInf.int * (IntInf.int * IntInf.int) option -&gt; IntInf.int * Random.gen
  val <a href="#val-isregularprime">isRegularPrime</a> : IntInf.int -&gt; bool
  val <a href="#val-sqrtmod">sqrtMod</a> : IntInf.int * IntInf.int -&gt; IntInf.int option
end
</pre>

## Types

### <a name="type-cert"></a>`cert`

```sml
type cert
```

Independently checkable primality certificate (Pratt / Pocklington / Atkin-Morain ECPP chain).

### <a name="type-cert_format"></a>`cert_format`

```sml
datatype cert_format =
    CertPari
  | CertPrimo
  | CertJson
```

Output format for exporting primality certificates.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-certpari"></a>`CertPari` |  | PARI/GP nested-vector ECPP/Pratt certificate format. |
| <a name="con-certprimo"></a>`CertPrimo` |  | Primo-compatible text certificate format. |
| <a name="con-certjson"></a>`CertJson` |  | Structured JSON certificate for external verifiers. |

## Primality testing and unconditional certificates

### <a name="val-ispseudoprime"></a>`isPseudoPrime`

```sml
val isPseudoPrime : IntInf.int -> bool
```

`isPseudoPrime n` tests whether `n > 1` is a Baillie-PSW strong pseudoprime.

**Equivalents** PARI/GP `ispseudoprime`; FLINT `fmpz_is_probabprime`; SymPy `isprime`.

### <a name="val-ispseudoprimepower"></a>`isPseudoPrimePower`

```sml
val isPseudoPrimePower : IntInf.int -> (IntInf.int * int) option
```

`isPseudoPrimePower n` returns `SOME (p, k)` (`k >= 1`) if `n = p^k` with `p` a BPSW pseudoprime, or `NONE`.

**Equivalents** PARI/GP `ispseudoprimepower`.

### <a name="val-isprime"></a>`isPrime`

```sml
val isPrime : IntInf.int -> bool
```

`isPrime n` proves unconditionally whether `n > 1` is prime via trial division, deterministic Miller-Rabin, APR-CL, or ECPP.

**Equivalents** PARI/GP `isprime`; FLINT `is_prime_aprcl`; Mathematica `PrimeQ`; SageMath `is_prime`.

### <a name="val-isprimepower"></a>`isPrimePower`

```sml
val isPrimePower : IntInf.int -> (IntInf.int * int) option
```

`isPrimePower n` returns `SOME (p, k)` (`k >= 1`) if `n = p^k` with `p` unconditionally prime, or `NONE`.

**Equivalents** PARI/GP `isprimepower`; SageMath `is_prime_power`.

### <a name="val-proveprime"></a>`provePrime`

```sml
val provePrime : IntInf.int -> cert option
```

`provePrime n` constructs an unconditionally checkable ECPP/Pratt primality certificate for `n`, or `NONE` if composite.

**Equivalents** PARI/GP `primecert`.

### <a name="val-verifycert"></a>`verifyCert`

```sml
val verifyCert : cert -> bool
```

`verifyCert c` independently checks every step of certificate `c` without trusting the prover.

**Equivalents** PARI/GP `primecertisvalid`.

### <a name="val-certifiedprime"></a>`certifiedPrime`

```sml
val certifiedPrime : cert -> IntInf.int
```

`certifiedPrime c` returns the integer `n` whose primality `c` certifies.

### <a name="val-exportcert"></a>`exportCert`

```sml
val exportCert : cert_format * cert -> string
```

`exportCert (fmt, c)` serializes certificate `c` into format `fmt`.

**Equivalents** PARI/GP `primecertexport`.

## Prime enumeration and counting

### <a name="val-nextprime"></a>`nextPrime`

```sml
val nextPrime : IntInf.int -> IntInf.int
```

`nextPrime n` returns the smallest prime `p >= n`.

**Equivalents** PARI/GP `nextprime`; FLINT `fmpz_nextprime`; SymPy `nextprime`.

### <a name="val-precprime"></a>`precPrime`

```sml
val precPrime : IntInf.int -> IntInf.int option
```

`precPrime n` returns `SOME p` for the largest prime `p <= n`, or `NONE` if `n < 2`.

**Equivalents** PARI/GP `precprime`; SymPy `prevprime`.

### <a name="val-nthprime"></a>`nthPrime`

```sml
val nthPrime : int -> IntInf.int
```

`nthPrime k` returns the `k`\-th prime (`k >= 1`, with `nthPrime 1 = 2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 1`.

**Equivalents** PARI/GP `prime`; SymPy `prime`; Mathematica [`Prime`](../str/Prime.md).

### <a name="val-firstprimes"></a>`firstPrimes`

```sml
val firstPrimes : int -> IntInf.int vector
```

`firstPrimes n` returns the vector of the first `n` primes (`n >= 0`).

**Equivalents** PARI/GP `primes(n)`.

### <a name="val-primesinrange"></a>`primesInRange`

```sml
val primesInRange : IntInf.int * IntInf.int -> IntInf.int vector
```

`primesInRange (lo, hi)` returns all primes `p` with `lo <= p <= hi` in ascending order.

**Equivalents** PARI/GP `primes([lo, hi])`; SymPy `primerange`.

### <a name="val-primepi"></a>`primePi`

```sml
val primePi : IntInf.int -> IntInf.int
```

`primePi x` computes the exact prime-counting function `pi(x)` (Meissel-Lehmer / Lagarias-Miller-Odlyzko).

**Equivalents** PARI/GP `primepi`; Mathematica `PrimePi`; SymPy `primepi`.

### <a name="val-randomprime"></a>`randomPrime`

```sml
val randomPrime : Random.gen * IntInf.int * (IntInf.int * IntInf.int) option -> IntInf.int * Random.gen
```

`randomPrime (rng, bound, congruenceOpt)` draws a uniform random prime `< bound` (optionally congruent to `a mod q`), returning `(p, nextRng)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `bound <= 2` or no prime exists in the class.

**Equivalents** PARI/GP `randomprime`; SageMath `random_prime`.

### <a name="val-isregularprime"></a>`isRegularPrime`

```sml
val isRegularPrime : IntInf.int -> bool
```

`isRegularPrime p` tests whether odd prime `p` is regular (does not divide the numerators of `B_2, ..., B_{p-3}`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not an odd prime.

**Equivalents** PARI/GP `primeisregular`.

## Modular square roots

### <a name="val-sqrtmod"></a>`sqrtMod`

```sml
val sqrtMod : IntInf.int * IntInf.int -> IntInf.int option
```

`sqrtMod (a, p)` computes a square root `r` of `a` modulo prime `p >= 2` (`r^2 = a (mod p)`), or `NONE` if non-residue.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** PARI/GP `sqrt(Mod(a, p))`; SymPy `sqrt_mod`.

---

<sub>Generated by runedoc from lib/math/nt/prime\_sig.sml; do not edit.</sub>
