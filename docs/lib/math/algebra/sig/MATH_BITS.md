# signature MATH_BITS

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MATH_BITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/math\_bits\_sig.sml](../../../../../lib/math/algebra/math_bits_sig.sml) |

## Synopsis

```sml
signature MATH_BITS
structure MathBits :> MATH_BITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathBits`](../str/MathBits.md) |  | [lib/math/algebra/math\_bits.sml](../../../../../lib/math/algebra/math_bits.sml) |

Exact integer bit, radix-digit, shift, valuation, and integer-root
operations over Rune's GMP-backed [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int).

**Equivalents** PARI/GP [`binary`](#val-binary), [`digits`](#val-digits), `fromdigits`, `bitand`, `bitor`,
`bitxor`, `bitneg`, `bitnegimply`, `bittest`, `bitset`, `bitclear`,
`bitflip`, `hammingweight`, `sumdigits`, [`shift`](#val-shift), `shiftmul`, [`valuation`](#val-valuation),
`logint`, `sqrtint`, `sqrtnint`, `issquare`, `ispower`, `ispolygonal`,
`exponent`.

## Contents

[Radix digits and bit operations](#radix-digits-and-bit-operations) &middot;
[Valuations, logarithms, and exact integer roots](#valuations-logarithms-and-exact-integer-roots)

## Interface

<pre>
signature MATH_BITS =
sig
  val <a href="#val-digits">digits</a> : IntInf.int * IntInf.int -&gt; IntInf.int list
  val <a href="#val-fromdigits">fromDigits</a> : IntInf.int list * IntInf.int -&gt; IntInf.int
  val <a href="#val-binary">binary</a> : IntInf.int -&gt; int list
  val <a href="#val-sumdigits">sumDigits</a> : IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-hammingweight">hammingWeight</a> : IntInf.int -&gt; int
  val <a href="#val-bitlength">bitLength</a> : IntInf.int -&gt; int
  val <a href="#val-bittest">bitTest</a> : IntInf.int * int -&gt; bool
  val <a href="#val-bitset">bitSet</a> : IntInf.int * int -&gt; IntInf.int
  val <a href="#val-bitclear">bitClear</a> : IntInf.int * int -&gt; IntInf.int
  val <a href="#val-bitflip">bitFlip</a> : IntInf.int * int -&gt; IntInf.int
  val <a href="#val-bitneg">bitNeg</a> : IntInf.int * int option -&gt; IntInf.int
  val <a href="#val-bitnegimply">bitNegImply</a> : IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-shift">shift</a> : IntInf.int * int -&gt; IntInf.int
  val <a href="#val-valuation">valuation</a> : IntInf.int * IntInf.int -&gt; (int * IntInf.int) option
  val <a href="#val-valuationrat">valuationRat</a> : Rational.t * IntInf.int -&gt; int option
  val <a href="#val-logint">logInt</a> : IntInf.int * IntInf.int -&gt; int * IntInf.int
  val <a href="#val-sqrtint">sqrtInt</a> : IntInf.int -&gt; IntInf.int * IntInf.int
  val <a href="#val-sqrtnint">sqrtnInt</a> : IntInf.int * int -&gt; IntInf.int
  val <a href="#val-issquare">isSquare</a> : IntInf.int -&gt; IntInf.int option
  val <a href="#val-ispower">isPower</a> : IntInf.int * int option -&gt; (int * IntInf.int) option
  val <a href="#val-ispolygonal">isPolygonal</a> : IntInf.int * IntInf.int -&gt; IntInf.int option
end
</pre>

## Radix digits and bit operations

### <a name="val-digits"></a>`digits`

```sml
val digits : IntInf.int * IntInf.int -> IntInf.int list
```

`digits (x, base)` returns the big-endian digits of `|x|` in `base >= 2` (`[]` for `0`).

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `base < 2`.

**Equivalents** PARI/GP [`digits`](#val-digits); Mathematica `IntegerDigits`; SageMath `Integer.digits`.

### <a name="val-fromdigits"></a>`fromDigits`

```sml
val fromDigits : IntInf.int list * IntInf.int -> IntInf.int
```

`fromDigits (ds, base)` evaluates big-endian digits `ds` in `base >= 2`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `base < 2`.

**Equivalents** PARI/GP `fromdigits`; Mathematica `FromDigits`.

### <a name="val-binary"></a>`binary`

```sml
val binary : IntInf.int -> int list
```

`binary x` returns the big-endian binary digits (`0`/`1`) of `|x|`.

**Equivalents** PARI/GP [`binary`](#val-binary).

### <a name="val-sumdigits"></a>`sumDigits`

```sml
val sumDigits : IntInf.int * IntInf.int -> IntInf.int
```

`sumDigits (x, base)` returns the sum of base-`base` digits of `|x|`.

**Equivalents** PARI/GP `sumdigits`.

### <a name="val-hammingweight"></a>`hammingWeight`

```sml
val hammingWeight : IntInf.int -> int
```

`hammingWeight x` returns the number of 1-bits in `|x|` (`popcount`).

**Equivalents** PARI/GP `hammingweight`; FLINT `fmpz_popcnt`; SageMath `Integer.popcount`.

### <a name="val-bitlength"></a>`bitLength`

```sml
val bitLength : IntInf.int -> int
```

`bitLength x` returns the bit length of `|x|` (`0` for `0`).

**Equivalents** FLINT `fmpz_bits`; SageMath `Integer.nbits`.

### <a name="val-bittest"></a>`bitTest`

```sml
val bitTest : IntInf.int * int -> bool
```

`bitTest (x, n)` tests bit `n >= 0` of two's-complement `x`.

**Equivalents** PARI/GP `bittest`.

### <a name="val-bitset"></a>`bitSet`

```sml
val bitSet : IntInf.int * int -> IntInf.int
```

`bitSet (x, n)` returns `x` with bit `n >= 0` set to `1`.

**Equivalents** PARI/GP `bitset`.

### <a name="val-bitclear"></a>`bitClear`

```sml
val bitClear : IntInf.int * int -> IntInf.int
```

`bitClear (x, n)` returns `x` with bit `n >= 0` cleared to `0`.

**Equivalents** PARI/GP `bitclear`.

### <a name="val-bitflip"></a>`bitFlip`

```sml
val bitFlip : IntInf.int * int -> IntInf.int
```

`bitFlip (x, n)` returns `x` with bit `n >= 0` toggled.

**Equivalents** PARI/GP `bitflip`.

### <a name="val-bitneg"></a>`bitNeg`

```sml
val bitNeg : IntInf.int * int option -> IntInf.int
```

`bitNeg (x, nOpt)` computes bitwise negation (`~x - 1`), truncated to `n` bits when `SOME n` (`n >= 0`).

**Equivalents** PARI/GP `bitneg`.

### <a name="val-bitnegimply"></a>`bitNegImply`

```sml
val bitNegImply : IntInf.int * IntInf.int -> IntInf.int
```

`bitNegImply (x, y)` computes `x andb (notb y)`.

**Equivalents** PARI/GP `bitnegimply`.

### <a name="val-shift"></a>`shift`

```sml
val shift : IntInf.int * int -> IntInf.int
```

`shift (x, n)` shifts `x` left by `n` bits (`n >= 0`) or right by `-n` bits toward zero (`n < 0`).

**Equivalents** PARI/GP [`shift`](#val-shift).

## Valuations, logarithms, and exact integer roots

### <a name="val-valuation"></a>`valuation`

```sml
val valuation : IntInf.int * IntInf.int -> (int * IntInf.int) option
```

`valuation (x, p)` returns `(v, u)` with `x = p^v * u` and `p` not dividing `u`, or `NONE` if `x = 0`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `|p| <= 1`.

**Equivalents** PARI/GP [`valuation`](#val-valuation); FLINT `fmpz_remove`; SageMath `Integer.valuation`.

### <a name="val-valuationrat"></a>`valuationRat`

```sml
val valuationRat : Rational.t * IntInf.int -> int option
```

`valuationRat (r, p)` returns the signed `p`\-adic valuation of nonzero rational `r`, or `NONE` if `r = 0`.

### <a name="val-logint"></a>`logInt`

```sml
val logInt : IntInf.int * IntInf.int -> int * IntInf.int
```

`logInt (x, b)` returns `(e, b^e)` where `e = floor(log_b x)` for `x >= 1`, `b >= 2`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x < 1` or `b < 2`.

**Equivalents** PARI/GP `logint`; FLINT `fmpz_flog`.

### <a name="val-sqrtint"></a>`sqrtInt`

```sml
val sqrtInt : IntInf.int -> IntInf.int * IntInf.int
```

`sqrtInt x` returns `(s, rem)` with `s = floor(sqrt x)` and `rem = x - s^2` for `x >= 0`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x < 0`.

**Equivalents** PARI/GP `sqrtint`; FLINT `fmpz_sqrtrem`; SymPy `integer_nthroot`.

### <a name="val-sqrtnint"></a>`sqrtnInt`

```sml
val sqrtnInt : IntInf.int * int -> IntInf.int
```

`sqrtnInt (x, n)` returns `floor(x^(1/n))` for `x >= 0`, `n >= 1`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x < 0` or `n < 1`.

**Equivalents** PARI/GP `sqrtnint`; FLINT `fmpz_root`; SymPy `integer_nthroot`.

### <a name="val-issquare"></a>`isSquare`

```sml
val isSquare : IntInf.int -> IntInf.int option
```

`isSquare x` returns `SOME s` (`s >= 0`) if `x = s^2`, or `NONE` otherwise.

**Equivalents** PARI/GP `issquare`; FLINT `fmpz_is_square`; SageMath `Integer.is_square`.

### <a name="val-ispower"></a>`isPower`

```sml
val isPower : IntInf.int * int option -> (int * IntInf.int) option
```

`isPower (x, kOpt)` checks whether `x = r^k` (for specific `k >= 2`, or largest `k >= 2` when `NONE`).

**Equivalents** PARI/GP `ispower`; FLINT `fmpz_is_perfect_power`; SymPy `perfect_power`.

### <a name="val-ispolygonal"></a>`isPolygonal`

```sml
val isPolygonal : IntInf.int * IntInf.int -> IntInf.int option
```

`isPolygonal (x, s)` returns `SOME n` if `x` is the `n`\-th `s`\-gonal number (`s >= 3`), or `NONE`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `s < 3`.

**Equivalents** PARI/GP `ispolygonal`.

---

<sub>Generated by runedoc from lib/math/algebra/math\_bits\_sig.sml; do not edit.</sub>
