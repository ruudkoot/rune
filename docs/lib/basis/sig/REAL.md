# signature REAL

[The Standard ML Basis Library](../README.md) &rsaquo; Numbers &rsaquo; **REAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 4 |
| Documentation | 64 of 64 entries documented |
| Tests | 1086 checks of 62 entries |
| Source | [lib/basis/sig\_real.sml](../../../../lib/basis/sig_real.sml) |

## Synopsis

```sml
signature REAL
structure LargeReal : REAL
structure Real : REAL where type real = real
structure Real32 :> REAL  (* optional *)
structure Real64 : REAL  (* optional *)
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LargeReal`](../str/Real.md) | LargeReal: the widest real type, which is [`Real`](../str/Real.md). | [lib/basis/real.sml](../../../../lib/basis/real.sml) |
| [`Real`](../str/Real.md) | Real: floating-point numbers of IEEE 754 double precision, the type of the top-level [`real`](#type-real) and of its literals. | [lib/basis/real.sml](../../../../lib/basis/real.sml) |
| [`Real32`](../str/Real32.md) | Real32: floating-point numbers of IEEE 754 single precision, binary32. | [lib/basis/real32.sml](../../../../lib/basis/real32.sml) |
| [`Real64`](../str/Real.md) | Real64: the reals of 64 bits, which are [`Real`](../str/Real.md). | [lib/basis/real.sml](../../../../lib/basis/real.sml) |

Floating-point numbers: IEEE 754 arithmetic, the numbers that are not
ordinary (the infinities, the NaNs and the negative zero), and the
conversions to and from integers and text.

[`Real`](../str/Real.md) is the default structure, [`LargeReal`](../str/Real.md) the widest, and the sized
ones are [`Real32`](../str/Real32.md) and [`Real64`](../str/Real.md). A NaN, "not a number", is what an
operation answers where there is no value to give: it is equal to nothing,
itself included, so [`==`](#val-op-eq-eq) is `false` for it and [`compare`](#val-compare) raises
[`IEEEReal.Unordered`](../sig/IEEE_REAL.md#exn-unordered). Because of that the equality of the language is not available
at [`real`](#type-real); use [`==`](#val-op-eq-eq) where equality is meant and [`Real.compare`](#val-compare) where an
order is.

There are two zeros, which [`==`](#val-op-eq-eq) says are equal and [`signBit`](#val-signbit) tells apart;
a computation that underflows keeps the sign it came from.

The functions that round come in two kinds: [`realFloor`](#val-realfloor) and its like stay
in [`real`](#type-real), [`floor`](#val-floor) and its like give an `int` and raise where the result
would not fit.

> **Implementation** `Real.real/binary64`. [`Real.real`](#type-real) is the top-level [`real`](#type-real),
> the 64-bit IEEE double ([`radix`](#val-radix) 2, [`precision`](#val-precision) 53\), and so are [`LargeReal`](../str/Real.md)
> and [`Real64`](../str/Real.md); the optional [`Real32`](../str/Real32.md) is binary32. The conversions to and
> from text are correctly rounded, through the C library.

## Contents

[The type](#the-type) &middot;
[The format](#the-format) &middot;
[Arithmetic](#arithmetic) &middot;
[Choosing](#choosing) &middot;
[Signs](#signs) &middot;
[Comparing](#comparing) &middot;
[Classifying](#classifying) &middot;
[Taking a real apart](#taking-a-real-apart) &middot;
[Rounding to a whole number](#rounding-to-a-whole-number) &middot;
[Text](#text)

## Interface

<pre>
signature REAL =
sig
  type <a href="#type-real">real</a>
  structure <a href="#str-math">Math</a> : MATH where type real = real
  val <a href="#val-radix">radix</a> : int
  val <a href="#val-precision">precision</a> : int
  val <a href="#val-maxfinite">maxFinite</a> : real
  val <a href="#val-minpos">minPos</a> : real
  val <a href="#val-minnormalpos">minNormalPos</a> : real
  val <a href="#val-posinf">posInf</a> : real
  val <a href="#val-neginf">negInf</a> : real
  val <a href="#val-op-plus">+</a> : real * real -&gt; real
  val <a href="#val-op-minus">-</a> : real * real -&gt; real
  val <a href="#val-op-star">*</a> : real * real -&gt; real
  val <a href="#val-op-slash">/</a> : real * real -&gt; real
  val <a href="#val-rem">rem</a> : real * real -&gt; real
  val <a href="#val-op-star-plus">*+</a> : real * real * real -&gt; real
  val <a href="#val-op-star-minus">*-</a> : real * real * real -&gt; real
  val <a href="#val-op-tilde">~</a> : real -&gt; real
  val <a href="#val-abs">abs</a> : real -&gt; real
  val <a href="#val-min">min</a> : real * real -&gt; real
  val <a href="#val-max">max</a> : real * real -&gt; real
  val <a href="#val-sign">sign</a> : real -&gt; int
  val <a href="#val-signbit">signBit</a> : real -&gt; bool
  val <a href="#val-samesign">sameSign</a> : real * real -&gt; bool
  val <a href="#val-copysign">copySign</a> : real * real -&gt; real
  val <a href="#val-compare">compare</a> : real * real -&gt; order
  val <a href="#val-comparereal">compareReal</a> : real * real -&gt; IEEEReal.real_order
  val <a href="#val-op-lt">&lt;</a> : real * real -&gt; bool
  val <a href="#val-op-lt-eq">&lt;=</a> : real * real -&gt; bool
  val <a href="#val-op-gt">&gt;</a> : real * real -&gt; bool
  val <a href="#val-op-gt-eq">&gt;=</a> : real * real -&gt; bool
  val <a href="#val-op-eq-eq">==</a> : real * real -&gt; bool
  val <a href="#val-op-bang-eq">!=</a> : real * real -&gt; bool
  val <a href="#val-op-question-eq">?=</a> : real * real -&gt; bool
  val <a href="#val-unordered">unordered</a> : real * real -&gt; bool
  val <a href="#val-isfinite">isFinite</a> : real -&gt; bool
  val <a href="#val-isnan">isNan</a> : real -&gt; bool
  val <a href="#val-isnormal">isNormal</a> : real -&gt; bool
  val <a href="#val-class">class</a> : real -&gt; IEEEReal.float_class
  val <a href="#val-tomanexp">toManExp</a> : real -&gt; {<a href="#fld-tomanexp.man">man</a> : real, <a href="#fld-tomanexp.exp">exp</a> : int}
  val <a href="#val-frommanexp">fromManExp</a> : {<a href="#fld-frommanexp.man">man</a> : real, <a href="#fld-frommanexp.exp">exp</a> : int} -&gt; real
  val <a href="#val-split">split</a> : real -&gt; {<a href="#fld-split.whole">whole</a> : real, <a href="#fld-split.frac">frac</a> : real}
  val <a href="#val-realmod">realMod</a> : real -&gt; real
  val <a href="#val-nextafter">nextAfter</a> : real * real -&gt; real
  val <a href="#val-checkfloat">checkFloat</a> : real -&gt; real
  val <a href="#val-realfloor">realFloor</a> : real -&gt; real
  val <a href="#val-realceil">realCeil</a> : real -&gt; real
  val <a href="#val-realtrunc">realTrunc</a> : real -&gt; real
  val <a href="#val-realround">realRound</a> : real -&gt; real
  val <a href="#val-floor">floor</a> : real -&gt; int
  val <a href="#val-ceil">ceil</a> : real -&gt; int
  val <a href="#val-trunc">trunc</a> : real -&gt; int
  val <a href="#val-round">round</a> : real -&gt; int
  val <a href="#val-toint">toInt</a> : IEEEReal.rounding_mode -&gt; real -&gt; int
  val <a href="#val-tolargeint">toLargeInt</a> : IEEEReal.rounding_mode -&gt; real -&gt; LargeInt.int
  val <a href="#val-fromint">fromInt</a> : int -&gt; real
  val <a href="#val-fromlargeint">fromLargeInt</a> : LargeInt.int -&gt; real
  val <a href="#val-tolarge">toLarge</a> : real -&gt; LargeReal.real
  val <a href="#val-fromlarge">fromLarge</a> : IEEEReal.rounding_mode -&gt; LargeReal.real -&gt; real
  val <a href="#val-fmt">fmt</a> : StringCvt.realfmt -&gt; real -&gt; string
  val <a href="#val-tostring">toString</a> : real -&gt; string
  val <a href="#val-scan">scan</a> : (char, 'a) StringCvt.reader -&gt; (real, 'a) StringCvt.reader
  val <a href="#val-fromstring">fromString</a> : string -&gt; real option
  val <a href="#val-todecimal">toDecimal</a> : real -&gt; IEEEReal.decimal_approx
  val <a href="#val-fromdecimal">fromDecimal</a> : IEEEReal.decimal_approx -&gt; real option
end
</pre>

## The type

### <a name="type-real"></a>`real`

```sml
type real
```

The type of floating-point numbers of this structure.

It does not admit equality: `=` would say that a NaN is equal to itself
and that the two zeros are different, and neither is what IEEE 754
means.

### <a name="str-math"></a>`Math`

```sml
structure Math : MATH where type real = real
```

A substructure: its members are described on the page of [`MATH`](../sig/MATH.md).

The elementary functions at this type: `sqrt`, `sin`, `ln` and the rest.

## The format

### <a name="val-radix"></a>`radix`

```sml
val radix : int
```

The base in which the significand is written: 2 for every binary format.

<details><summary>Tests (4)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `two` &middot; `same-as-Real`

For `LargeReal`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `same-as-Real`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `2`

</details>

### <a name="val-precision"></a>`precision`

```sml
val precision : int
```

The number of digits of the significand, in base [`radix`](#val-radix).

> **Implementation** `Real.precision/double`. 53 for binary64, which is 52
> stored bits and the leading one that is not stored. The arithmetic must
> show that precision and no more: `1.0 + 2^~52` is greater than `1.0`,
> and `1.0 + 2^~53` rounds back to `1.0`.

<details><summary>Tests (7)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `double` &middot; `one-plus-ulp` &middot; `one-plus-half-ulp` &middot; `no-extended-precision` &middot; `at-least-Real`

For `LargeReal`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `at-least-Real`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `24`

</details>

### <a name="val-maxfinite"></a>`maxFinite`

```sml
val maxFinite : real
```

The largest finite number of this type.

<details><summary>Tests (9)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `value` &middot; `literal` &middot; `is-finite` &middot; `doubling-overflows` &middot; `plus-ulp-overflows` &middot; `plus-small-is-absorbed` &middot; `at-least-Real`

For `LargeReal`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `at-least-Real`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `binary32`

</details>

### <a name="val-minpos"></a>`minPos`

```sml
val minPos : real
```

The smallest positive number of this type, which is subnormal and has few digits of precision.

<details><summary>Tests (7)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `value` &middot; `positive` &middot; `half-is-zero` &middot; `not-normal` &middot; `at-most-Real`

For `LargeReal`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `at-most-Real`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `2^-149`

</details>

### <a name="val-minnormalpos"></a>`minNormalPos`

```sml
val minNormalPos : real
```

The smallest positive normal number: the smallest with the full [`precision`](#val-precision) digits.

<details><summary>Tests (6)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `value` &middot; `literal` &middot; `is-normal` &middot; `below-is-subnormal` &middot; `ratio-to-minPos`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `2^-126`

</details>

### <a name="val-posinf"></a>`posInf`

```sml
val posInf : real
```

Positive infinity, what a computation that grows without bound gives.

<details><summary>Tests (4)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `above-maxFinite` &middot; `one-over-zero` &middot; `not-finite`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `infinite`

</details>

### <a name="val-neginf"></a>`negInf`

```sml
val negInf : real
```

Negative infinity.

<details><summary>Tests (4)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `below-minus-maxFinite` &middot; `minus-one-over-zero` &middot; `negated-posInf`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `infinite`

</details>

## Arithmetic

### <a name="val-op-plus"></a>`+`

```sml
val + : real * real -> real
```

`x + y` is the sum, correctly rounded.

<details><summary>Other implementations (1)</summary>

- **MLKit** &mdash; the optimiser compiles 0.0 + e and e + 0.0 as e, so 0.0 + \~0.0 is \~0.0, not 0.0 (with --no\_optimiser it is 0.0)

</details>

<details><summary>Tests (21)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic` &middot; `negative` &middot; `double-rounding` &middot; `finite-posInf` &middot; `finite-negInf` &middot; `posInf-posInf` &middot; `negInf-negInf` &middot; `posInf-negInf` &middot; `negInf-posInf` &middot; `nan-left` &middot; `nan-right` &middot; `overflow-is-posInf` &middot; `zero-plus-negzero` &middot; `negzero-plus-negzero` &middot; `law-commutative`

For `LargeReal`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `exact` &middot; `tie-to-even` &middot; `rounds-up` &middot; `overflow` &middot; `TO_POSINF`

</details>

### <a name="val-op-minus"></a>`-`

```sml
val - : real * real -> real
```

`x - y` is the difference, correctly rounded.

<details><summary>Tests (13)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic` &middot; `finite-minus-negInf` &middot; `finite-minus-posInf` &middot; `posInf-minus-finite` &middot; `posInf-minus-negInf` &middot; `negInf-minus-posInf` &middot; `posInf-minus-posInf` &middot; `negInf-minus-negInf` &middot; `nan` &middot; `equal-operands-give-plus-zero` &middot; `law-is-plus-negation`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `rounds` &middot; `infinities`

</details>

### <a name="val-op-star"></a>`*`

```sml
val * : real * real -> real
```

`x * y` is the product, correctly rounded.

<details><summary>Tests (17)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic` &middot; `signs` &middot; `zero-posInf` &middot; `negInf-zero` &middot; `negzero-posInf` &middot; `negative-negInf` &middot; `posInf-negInf` &middot; `posInf-posInf` &middot; `positive-negInf` &middot; `nan` &middot; `overflow` &middot; `underflow-to-zero` &middot; `negative-underflow-to-negzero` &middot; `signed-zero` &middot; `law-halving-doubling-exact`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `rounds` &middot; `underflow`

</details>

### <a name="val-op-slash"></a>`/`

```sml
val / : real * real -> real
```

`x / y` is the quotient, correctly rounded.

Division by zero is not an error here: it gives an infinity of the
right sign, and `0.0 / 0.0` gives a NaN.

<details><summary>Tests (22)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic` &middot; `zero-by-zero` &middot; `posInf-by-posInf` &middot; `negInf-by-posInf` &middot; `posInf-by-negInf` &middot; `finite-by-zero` &middot; `negative-by-zero` &middot; `finite-by-negzero` &middot; `negative-by-negzero` &middot; `posInf-by-finite` &middot; `posInf-by-negative` &middot; `negInf-by-zero` &middot; `finite-by-posInf` &middot; `negative-by-posInf` &middot; `finite-by-negInf` &middot; `negative-by-negInf` &middot; `nan` &middot; `correctly-rounded-third`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `one-third` &middot; `by-zero` &middot; `zero-by-zero` &middot; `TO_ZERO`

</details>

### <a name="val-rem"></a>`rem`

```sml
val rem : real * real -> real
```

`rem (x, y)` is what is left of `x` after taking away a whole number of `y`: `x - n * y` with `n` the quotient rounded towards zero.

It is computed exactly, whatever the magnitudes, and is a NaN when `x`
is infinite or `y` is zero; for an infinite `y` it is `x`.

> **Reading** `Real.rem/exact-multiple-negative-x`. The sign of a zero
> remainder is left open: the specification asks for the sign of `x`, and
> the definition `x - n * y` gives a positive zero.

<details><summary>Other implementations (6)</summary>

- **MLton** &mdash; Real.rem (0.0, 0.0) is 0.0, not NaN
- **MLton** &mdash; Real.rem computes x - n\*y in floating point: rem (1.5E12, 3.1E\~10) = 2.44140625E\~4, larger than y
- **SML/NJ** &mdash; Real.rem (x, inf) is NaN, not x
- **SML/NJ** &mdash; Real.rem is inexact: rem (210.25, 176.25) = 34.000000000000007
- **SML/NJ** &mdash; rem (±inf, y) is a zero, not NaN
- **SML/NJ** &mdash; rem (x, ±0.0) is a zero, not NaN

</details>

<details><summary>Tests (25)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic` &middot; `negative-x` &middot; `negative-y` &middot; `both-negative` &middot; `x-smaller-than-y` &middot; `exact-multiple` &middot; `exact-multiple-negative-x` &middot; `fractional-y` &middot; `posInf-x` &middot; `negInf-x` &middot; `zero-y` &middot; `negzero-y` &middot; `zero-by-zero` &middot; `posInf-y` &middot; `negInf-y` &middot; `zero-x-posInf-y` &middot; `both-infinite` &middot; `nan-x` &middot; `nan-y` &middot; `large-quotient` &middot; `huge-exact-quotient` &middot; `law-agrees-with-Int-rem` &middot; `law-sign-and-magnitude`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `exact` &middot; `sign-of-dividend`

</details>

### <a name="val-op-star-plus"></a>`*+`

```sml
val *+ : real * real * real -> real
```

`*+ (x, y, z)` is `x * y + z`.

> **Implementation** `Real.*+/fused`. Whether the multiplication and the
> addition are rounded once or twice is left to the implementation.

<details><summary>Tests (9)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic` &middot; `negative` &middot; `posInf-product` &middot; `posInf-times-zero` &middot; `posInf-plus-negInf` &middot; `finite-plus-negInf` &middot; `nan` &middot; `law-small-integers`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `exact`

</details>

### <a name="val-op-star-minus"></a>`*-`

```sml
val *- : real * real * real -> real
```

`*- (x, y, z)` is `x * y - z`.

<details><summary>Tests (7)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic` &middot; `negative` &middot; `posInf-minus-posInf` &middot; `posInf-minus-negInf` &middot; `finite-minus-posInf` &middot; `nan`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `exact`

</details>

### <a name="val-op-tilde"></a>`~`

```sml
val ~ : real -> real
```

`~x` is `x` with its sign bit inverted, the zeros and the NaNs included.

<details><summary>Tests (11)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic` &middot; `negative` &middot; `posInf` &middot; `negInf` &middot; `zero` &middot; `negzero` &middot; `nan` &middot; `flips-nan-sign` &middot; `zero-literal-has-sign-bit`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `negates` &middot; `zero`

</details>

### <a name="val-abs"></a>`abs`

```sml
val abs : real -> real
```

`abs x` is `x` with its sign bit clear.

<details><summary>Tests (11)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `positive` &middot; `negative` &middot; `zero` &middot; `negzero` &middot; `posInf` &middot; `negInf` &middot; `nan` &middot; `negative-nan-sign-cleared` &middot; `toplevel`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `negative` &middot; `negInf`

</details>

## Choosing

### <a name="val-min"></a>`min`

```sml
val min : real * real -> real
```

`min (x, y)` is the smaller of the two, or the one that is not a NaN when the other is.

When both are NaNs the result is a NaN.

<details><summary>Tests (13)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic` &middot; `swapped` &middot; `negative` &middot; `negInf` &middot; `posInf` &middot; `nan-left` &middot; `nan-right` &middot; `nan-and-posInf` &middot; `nan-both` &middot; `zeros` &middot; `law-min-le-max`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `smaller` &middot; `nan`

</details>

### <a name="val-max"></a>`max`

```sml
val max : real * real -> real
```

`max (x, y)` is the larger of the two, or the one that is not a NaN when the other is.

When both are NaNs the result is a NaN.

<details><summary>Tests (11)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic` &middot; `swapped` &middot; `negative` &middot; `posInf` &middot; `negInf` &middot; `nan-left` &middot; `nan-right` &middot; `nan-and-negInf` &middot; `nan-both`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `larger` &middot; `nan`

</details>

## Signs

### <a name="val-sign"></a>`sign`

```sml
val sign : real -> int
```

`sign x` is \~1, 0 or 1, as `x` is negative, zero or positive.

**Raises** [`Domain`](../sig/GENERAL.md#exn-domain) if `x` is a NaN.

**Example** `sign ~0.0 = 0`

<details><summary>Tests (13)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `positive` &middot; `negative` &middot; `zero` &middot; `negzero` &middot; `posInf` &middot; `negInf` &middot; `minPos` &middot; `minus-minPos` &middot; `Domain-nan` (raises Domain) &middot; `law-matches-comparison`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `negative` &middot; `zero` &middot; `Domain-nan` (raises Domain)

</details>

### <a name="val-signbit"></a>`signBit`

```sml
val signBit : real -> bool
```

`signBit x` is `true` when the sign bit of `x` is set.

> **Reading** `Real.signBit/zeros`. It looks at the bit and not at the value,
> so it tells the two zeros apart and answers for a NaN as well.

**Example** `signBit ~0.0 = true`

<details><summary>Tests (12)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `positive` &middot; `negative` &middot; `zero` &middot; `negzero` &middot; `posInf` &middot; `negInf` &middot; `computed-negzero` &middot; `negative-nan-sign` &middot; `positive-nan` &middot; `law-is-negative`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `negative-zero` &middot; `positive`

</details>

### <a name="val-samesign"></a>`sameSign`

```sml
val sameSign : real * real -> bool
```

`sameSign (x, y)` is `true` when `x` and `y` have the same sign bit.

**Law** `sameSign (x, y) = (signBit x = signBit y)` (for every `x : real`, `y : real`)

<details><summary>Tests (10)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `both-positive` &middot; `both-negative` &middot; `different` &middot; `zeros-differ` &middot; `negzero-negative` &middot; `zero-posInf` &middot; `differing-nan-sign` &middot; `law-is-signBit-equality`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `zeros` &middot; `negatives`

</details>

### <a name="val-copysign"></a>`copySign`

```sml
val copySign : real * real -> real
```

`copySign (x, y)` is `x` with the sign bit of `y`.

<details><summary>Tests (14)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `to-negative` &middot; `to-positive` &middot; `unchanged` &middot; `sign-of-negzero` &middot; `sign-of-zero` &middot; `zero` &middot; `negzero` &middot; `posInf` &middot; `sign-of-negInf` &middot; `from-negative-nan-sign` &middot; `sign-of-positive-nan` &middot; `nan` &middot; `law-sign-and-magnitude`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `negative`

</details>

## Comparing

### <a name="val-compare"></a>`compare`

```sml
val compare : real * real -> order
```

`compare (x, y)` orders two reals.

**Raises** [`IEEEReal.Unordered`](../sig/IEEE_REAL.md#exn-unordered) if either is a NaN.

<details><summary>Tests (17)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `less` &middot; `equal` &middot; `greater` &middot; `zeros-equal` &middot; `infinities` &middot; `posInf-equal` &middot; `maxFinite-posInf` &middot; `subnormals` &middot; `nan-left-raises` (raises any) &middot; `nan-right-raises` (raises any) &middot; `nan-both-raises` (raises any) &middot; `Unordered-nan-left` (raises) &middot; `Unordered-nan-right` (raises) &middot; `Unordered-nan-both` (raises)

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `less` &middot; `zeros` &middot; `Unordered-nan` (raises)

</details>

### <a name="val-comparereal"></a>`compareReal`

```sml
val compareReal : real * real -> IEEEReal.real_order
```

`compareReal (x, y)` orders two reals, and answers `UNORDERED` where a NaN makes the question meaningless.

**Example** `compareReal (0.0 / 0.0, 1.0) = IEEEReal.UNORDERED`

<details><summary>Tests (11)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `less` &middot; `equal` &middot; `greater` &middot; `zeros-equal` &middot; `infinities` &middot; `nan-left` &middot; `nan-right` &middot; `nan-both` &middot; `law-agrees-with-compare`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `unordered` &middot; `greater`

</details>

### <a name="val-op-lt"></a><a name="val-op-lt-eq"></a><a name="val-op-gt"></a><a name="val-op-gt-eq"></a>`<`, `<=`, `>`, `>=`

```sml
val < : real * real -> bool
val <= : real * real -> bool
val > : real * real -> bool
val >= : real * real -> bool
```

`x < y`, `x <= y`, `x > y` and `x >= y` compare two reals.

Every one of them is `false` when either side is a NaN, so `x <= y` is
not the negation of `x > y`.

<details><summary>Tests (19)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `less` &middot; `equal` &middot; `greater` &middot; `zeros` &middot; `negInf-posInf` &middot; `maxFinite-posInf` &middot; `nan-left` &middot; `nan-right` &middot; `nan-posInf` &middot; `no-reversal-with-nan` &middot; `toplevel-overloaded` &middot; `law-trichotomy` &middot; `posInf-posInf` &middot; `nan-both` &middot; `posInf-maxFinite`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `less` &middot; `nan` &middot; `equal` &middot; `greater`

</details>

### <a name="val-op-eq-eq"></a>`==`

```sml
val == : real * real -> bool
```

`== (x, y)` is `true` when `x` and `y` are the same number.

The two zeros are the same number; a NaN is not even equal to itself.
This is the equality of IEEE 754 and what a program should use at
[`real`](#type-real). The specification writes it infix, which a program must declare
(`infix 4 ==`) before it can do the same.

**Example** `== (0.0, ~0.0) = true`

**Example** `== (0.0 / 0.0, 0.0 / 0.0) = false`

<details><summary>Tests (10)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `equal` &middot; `different` &middot; `zeros` &middot; `posInf` &middot; `infinities` &middot; `nan-nan` &middot; `nan-left` &middot; `nan-right`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `zeros` &middot; `nan`

</details>

### <a name="val-op-bang-eq"></a>`!=`

```sml
val != : real * real -> bool
```

`!= (x, y)` is the negation of `== (x, y)`, so it is `true` when either is a NaN.

<details><summary>Tests (9)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `equal` &middot; `different` &middot; `zeros` &middot; `nan-nan` &middot; `nan-left` &middot; `nan-right` &middot; `law-is-not-equal`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `nan` &middot; `equal`

</details>

### <a name="val-op-question-eq"></a>`?=`

```sml
val ?= : real * real -> bool
```

`?= (x, y)` is `true` when `x` and `y` are equal or either is a NaN: "unordered or equal".

**Law** `?= (x, y) = (unordered (x, y) orelse == (x, y))` (for every `x : real`, `y : real`)

<details><summary>Tests (10)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `equal` &middot; `different` &middot; `zeros` &middot; `nan-left` &middot; `nan-right` &middot; `nan-both` &middot; `infinities` &middot; `posInf`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `nan` &middot; `different`

</details>

### <a name="val-unordered"></a>`unordered`

```sml
val unordered : real * real -> bool
```

`unordered (x, y)` is `true` when either is a NaN, so that no order relates them.

<details><summary>Tests (7)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `ordered` &middot; `infinities` &middot; `nan-left` &middot; `nan-right` &middot; `nan-both`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `nan` &middot; `numbers`

</details>

## Classifying

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : real -> bool
```

`isFinite x` is `true` when `x` is neither an infinity nor a NaN.

<details><summary>Tests (9)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `ordinary` &middot; `zero` &middot; `maxFinite` &middot; `minPos` &middot; `posInf` &middot; `negInf` &middot; `nan`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `maxFinite` &middot; `posInf`

</details>

### <a name="val-isnan"></a>`isNan`

```sml
val isNan : real -> bool
```

`isNan x` is `true` when `x` is a NaN.

**Example** `isNan (0.0 / 0.0) = true`

<details><summary>Tests (9)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `nan` &middot; `zero-by-zero` &middot; `negative-nan` &middot; `ordinary` &middot; `posInf` &middot; `negInf` &middot; `zero`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `nan` &middot; `infinity`

</details>

### <a name="val-isnormal"></a>`isNormal`

```sml
val isNormal : real -> bool
```

`isNormal x` is `true` when `x` is an ordinary number: finite, not zero and not subnormal.

<details><summary>Tests (14)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `ordinary` &middot; `maxFinite` &middot; `minNormalPos` &middot; `negative-minNormalPos` &middot; `zero` &middot; `negzero` &middot; `largest-subnormal` &middot; `minPos` &middot; `negative-subnormal` &middot; `posInf` &middot; `negInf` &middot; `nan`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `minNormalPos` &middot; `minPos`

</details>

### <a name="val-class"></a>`class`

```sml
val class : real -> IEEEReal.float_class
```

`class x` is which of the five kinds of number `x` is.

<details><summary>Tests (19)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `nan` &middot; `negative-nan` &middot; `posInf` &middot; `negInf` &middot; `zero` &middot; `negzero` &middot; `normal` &middot; `negative-normal` &middot; `maxFinite` &middot; `minNormalPos` &middot; `largest-subnormal` &middot; `minPos` &middot; `negative-subnormal` &middot; `law-agrees-with-predicates`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `subnormal` &middot; `normal` &middot; `zero` &middot; `inf` &middot; `nan`

</details>

## Taking a real apart

### <a name="val-tomanexp"></a>`toManExp`

```sml
val toManExp : real -> {man : real, exp : int}
```

`toManExp x` is the significand and the exponent of `x`: the `man` and `exp` for which `x` is `man * radix^exp`.

> **Reading** `Real.toManExp/one`. The specification writes the range of the
> significand as "1.0 \<= man \* radix \< radix", which for radix 2 means
> `0.5 <= |man| < 1.0`: the convention of C's `frexp`, and not the one
> that puts the point after the first digit. For a zero, an infinity or a
> NaN the significand is `x` itself; the exponent of a zero is 0, and that
> of an infinity or a NaN is left open.

**Example** `(fn {man, exp} => (toString man, exp)) (toManExp 8.0) = ("0.5", 4)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tomanexp.man"></a>`man` | `real` |  |
| <a name="fld-tomanexp.exp"></a>`exp` | `int` |  |

<details><summary>Tests (19)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `one` &middot; `eight` &middot; `three-quarters` &middot; `negative` &middot; `small` &middot; `zero` &middot; `negzero` &middot; `maxFinite` &middot; `minNormalPos` &middot; `minPos` &middot; `subnormal` &middot; `posInf-man` &middot; `negInf-man` &middot; `nan-man` &middot; `law-man-in-range` &middot; `law-exp-is-scale` &middot; `huge-two-to-the-1023rd`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `six` &middot; `minPos`

</details>

### <a name="val-frommanexp"></a>`fromManExp`

```sml
val fromManExp : {man : real, exp : int} -> real
```

`fromManExp {man, exp}` is `man * radix^exp`.

The result can be a zero or an infinity even for a finite `man` that is
not zero, where the product underflows or overflows. A zero, an infinity
or a NaN as `man` is the result.

**Example** `toString (fromManExp {man = 0.75, exp = 4}) = "12"`

**Law** `== (fromManExp (toManExp x), x)` for `isFinite x` (for every `x : real`)

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frommanexp.man"></a>`man` | `real` |  |
| <a name="fld-frommanexp.exp"></a>`exp` | `int` |  |

<details><summary>Other implementations (2)</summary>

- **SML/NJ** &mdash; fromManExp {man = 0.5, exp = \~1073} is 0.0, not minPos: every result below 2^-1021 is 0.0 (docs/bugreport/smlnj/Real.fromManExp; smlnj/legacy\#254, closed as fixed in 110.99.3)
- **Poly/ML 5.9.2** &mdash; fromManExp {man = minPos, exp = 2074} is inf, not 2^1000

</details>

<details><summary>Tests (25)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `one` &middot; `unnormalized-man` &middot; `negative-man` &middot; `zero-exp` &middot; `maxFinite` &middot; `minPos` &middot; `overflow` &middot; `negative-overflow` &middot; `underflow` &middot; `far-underflow` &middot; `negative-underflow` &middot; `wide-exp-up` &middot; `wide-exp-subnormal-to-large` &middot; `zero-man` &middot; `negzero-man` &middot; `posInf-man` &middot; `negInf-man` &middot; `nan-man` &middot; `law-inverts-toManExp` &middot; `huge-man-wide-exp-down` &middot; `huge-man-zero-exp` &middot; `huge-man-overflow`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `exact` &middot; `overflow` &middot; `rounds-to-minPos`

</details>

### <a name="val-split"></a>`split`

```sml
val split : real -> {whole : real, frac : real}
```

`split x` is the whole part and the fractional part of `x`, each with the sign of `x`.

The whole part is `x` rounded towards zero. For an infinity the
fractional part is a zero, and for a NaN both are NaNs.

**Law** `== (#whole (split x) + #frac (split x), x)` for `not (isNan x)` (for every `x : real`)

**Example** `(fn {whole, frac} => (toString whole, toString frac)) (split ~1.5) = ("~1", "~0.5")`

**Counterexample** `== (#whole (split (0.0 / 0.0)) + #frac (split (0.0 / 0.0)), 0.0 / 0.0)`, for a NaN is equal to nothing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-split.whole"></a>`whole` | `real` |  |
| <a name="fld-split.frac"></a>`frac` | `real` |  |

<details><summary>Tests (16)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic` &middot; `negative` &middot; `fraction-only` &middot; `negative-fraction-only` &middot; `integral` &middot; `negative-integral` &middot; `zero` &middot; `negzero` &middot; `huge` &middot; `largest-fraction` &middot; `minPos` &middot; `posInf` &middot; `negInf` &middot; `nan` &middot; `law-parts`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `negative`

</details>

### <a name="val-realmod"></a>`realMod`

```sml
val realMod : real -> real
```

`realMod x` is the fractional part of `x`, with its sign.

**Law** `realMod x = #frac (split x)` (for every `x : real`)

<details><summary>Other implementations (1)</summary>

- **SML/NJ** &mdash; realFloor, realCeil and realTrunc are inexact beyond 2^52 (realFloor 1E300 \<\> 1E300, realCeil maxFinite = inf)

</details>

<details><summary>Tests (10)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic` &middot; `negative` &middot; `integral` &middot; `negative-integral` &middot; `huge` &middot; `posInf` &middot; `negInf` &middot; `nan` &middot; `law-is-frac-of-split`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `fraction`

</details>

### <a name="val-nextafter"></a>`nextAfter`

```sml
val nextAfter : real * real -> real
```

`nextAfter (x, y)` is the number of this type next to `x` in the direction of `y`.

> **Reading** `Real.nextAfter/equal-zeros-returns-r`. "If `r = t` then it
> returns `r`": the two zeros are equal, so `nextAfter (~0.0, 0.0)` is
> `~0.0`. C's `nextafter` returns `t` there, and MLton and Poly/ML follow
> C.

A NaN in either argument gives a NaN; else an infinity `x` is the
result, whatever `y` is.

**Example** `== (nextAfter (0.0, 1.0), minPos) = true`

<details><summary>Other implementations (3)</summary>

- **MLton, Poly/ML, MLKit** &mdash; another reading of the specification: nextAfter (r, t) with r = t returns t, as C's nextafter does; the test takes the reading of SML/NJ, r ("If r = t then it returns r", and 0.0 = \~0.0)
- **Poly/ML** &mdash; Real.nextAfter (posInf, 0.0) is maxFinite, not posInf
- **MLton, Poly/ML 5.9.2** &mdash; another reading of the specification: as Real.nextAfter/equal-zeros-returns-r\*: returns t

</details>

<details><summary>Tests (35)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `infinity-and-NaN` &middot; `up-from-one` &middot; `down-from-one` &middot; `towards-posInf` &middot; `towards-negInf` &middot; `negative-up` &middot; `negative-down` &middot; `equal` &middot; `equal-zeros` &middot; `equal-zeros-returns-r` &middot; `equal-zeros-returns-r-positive` &middot; `zero-up` &middot; `zero-down` &middot; `negzero-up` &middot; `minPos-down` &middot; `subnormal-to-normal` &middot; `maxFinite-up` &middot; `maxFinite-down` &middot; `nan-first` &middot; `nan-second` &middot; `posInf-equal` &middot; `negInf-equal` &middot; `posInf-towards-zero` &middot; `negInf-towards-zero` &middot; `law-monotone` &middot; `law-adjacent`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `up` &middot; `down` &middot; `maxFinite-up` &middot; `zero-down` &middot; `minNormalPos-down` &middot; `negative-away` &middot; `nan` &middot; `equal-zeros-returns-r` &middot; `equal-zeros-returns-r-positive`

</details>

### <a name="val-checkfloat"></a>`checkFloat`

```sml
val checkFloat : real -> real
```

`checkFloat x` is `x` when it is finite, and raises otherwise.

It is how a program turns the silent results of IEEE arithmetic into
exceptions at the point it chooses.

**Raises** [`Overflow`](../sig/GENERAL.md#exn-overflow) if `x` is an infinity; [`Div`](../sig/GENERAL.md#exn-div) if `x` is a NaN.

<details><summary>Tests (10)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `ordinary` &middot; `negzero` &middot; `maxFinite` &middot; `minPos` &middot; `Overflow-posInf` (raises Overflow) &middot; `Overflow-negInf` (raises Overflow) &middot; `Div-nan` (raises Div)

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `finite` &middot; `Overflow-inf` (raises Overflow) &middot; `Div-nan` (raises Div)

</details>

## Rounding to a whole number

### <a name="val-realfloor"></a>`realFloor`

```sml
val realFloor : real -> real
```

`realFloor x` is the largest whole number that is not greater than `x`, as a [`real`](#type-real).

An infinity and a NaN are returned as they are, by [`realCeil`](#val-realceil),
[`realTrunc`](#val-realtrunc) and [`realRound`](#val-realround) too.

**Example** `toString (realFloor ~1.5) = "~2"`

> **Reading** `Real.realFloor/negzero-sign`. The specification is silent
> about the sign of a zero result; IEEE 754 keeps the sign of the operand,
> so `realFloor ~0.5` is `~0.0`. The same holds for [`realCeil`](#val-realceil),
> [`realTrunc`](#val-realtrunc) and [`realRound`](#val-realround).

<details><summary>Other implementations (3)</summary>

- **SML/NJ** &mdash; Real.realFloor 0.0 is \~0.0
- **SML/NJ** &mdash; realFloor, realCeil and realTrunc are inexact beyond 2^52 (realFloor 1E300 \<\> 1E300, realCeil maxFinite = inf)
- **SML/NJ** &mdash; realCeil, realTrunc and realRound lose the sign of a zero result

</details>

<details><summary>Tests (13)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `positive` &middot; `negative` &middot; `integral` &middot; `small-negative` &middot; `zero` &middot; `huge` &middot; `negative-huge` &middot; `posInf` &middot; `negInf` &middot; `nan` &middot; `negzero-sign` &middot; `law-bounds`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `negative`

</details>

### <a name="val-realceil"></a>`realCeil`

```sml
val realCeil : real -> real
```

`realCeil x` is the smallest whole number that is not less than `x`, as a [`real`](#type-real).

**Example** `toString (realCeil ~1.5) = "~1"`

<details><summary>Other implementations (2)</summary>

- **SML/NJ** &mdash; realFloor, realCeil and realTrunc are inexact beyond 2^52 (realFloor 1E300 \<\> 1E300, realCeil maxFinite = inf)
- **SML/NJ** &mdash; realCeil, realTrunc and realRound lose the sign of a zero result

</details>

<details><summary>Tests (11)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `positive` &middot; `negative` &middot; `integral` &middot; `small-positive` &middot; `huge` &middot; `posInf` &middot; `negInf` &middot; `nan` &middot; `negzero-sign` &middot; `law-bounds`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `positive`

</details>

### <a name="val-realtrunc"></a>`realTrunc`

```sml
val realTrunc : real -> real
```

`realTrunc x` is `x` rounded towards zero, as a [`real`](#type-real).

**Example** `toString (realTrunc ~1.5) = "~1"`

<details><summary>Other implementations (2)</summary>

- **SML/NJ** &mdash; realFloor, realCeil and realTrunc are inexact beyond 2^52 (realFloor 1E300 \<\> 1E300, realCeil maxFinite = inf)
- **SML/NJ** &mdash; realCeil, realTrunc and realRound lose the sign of a zero result

</details>

<details><summary>Tests (10)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `positive` &middot; `negative` &middot; `fraction` &middot; `huge` &middot; `posInf` &middot; `negInf` &middot; `nan` &middot; `negzero-sign` &middot; `law-towards-zero`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `negative`

</details>

### <a name="val-realround"></a>`realRound`

```sml
val realRound : real -> real
```

`realRound x` is `x` rounded to the nearest whole number, as a [`real`](#type-real).

> **Reading** `Real.realRound/tie-half`. A value exactly between two whole
> numbers goes to the even one, as it does for [`round`](#val-round): the specification
> states the rule under [`round`](#val-round) alone, and IEEE 754's rounding to an
> integral value agrees.

<details><summary>Other implementations (13)</summary>

- **Poly/ML** &mdash; realRound of 0.49999999999999994 is 1 (it adds 0.5 and floors; round gives 0)
- **Poly/ML** &mdash; Real.realRound (2^52 + 1) is 2^52 + 2, and realRound \~(2^52 + 1) is \~2^52
- **Poly/ML** &mdash; realRound depends on the rounding mode: it is floor (x + 0.5), or ceil (x - 0.5) for an even number and a half, and the sum is rounded in the mode that is set (libpolyml/reals.cpp, PolyRealRound), so that 0.49999999999999994 gives 1, 2^52 + 1 gives 2^52 + 2, a zero result loses its sign, and under TO\_NEGINF realRound 0.5 is \~0.0
- **Poly/ML** &mdash; realRound depends on the rounding mode: it adds 0.5 and the sum is rounded in the mode that is set (libpolyml/reals.cpp, PolyRealRound)
- **Poly/ML** &mdash; Real.realRound (\~0.25) is 0.0, not \~0.0
- **SML/NJ** &mdash; realFloor, realCeil and realTrunc are inexact beyond 2^52 (realFloor 1E300 \<\> 1E300, realCeil maxFinite = inf)
- **SML/NJ** &mdash; realRound is x + 2^52 - 2^52 (x - 2^52 + 2^52 below zero) to nearest, and the sum is rounded: Real.realRound (2^52 + 1) is 2^52, realRound \~(2^52 + 1) is \~2^52
- **SML/NJ** &mdash; realRound loses the sign of a zero result whatever the rounding mode: realRound \~0.5 is 0.0
- **SML/NJ** &mdash; realRound loses the sign of a zero result whatever the rounding mode: realRound \~0.49999999999999994 is 0.0
- **SML/NJ** &mdash; realCeil, realTrunc and realRound lose the sign of a zero result
- **MLKit** &mdash; realRound depends on the rounding mode, as (x + 2^52) - 2^52 would: under TO\_POSINF realRound 2.5 is 3.0, under TO\_NEGINF realRound 1.5 is 1.0 and realRound 0.5 is \~0.0
- **MLKit** &mdash; realRound depends on the rounding mode: under TO\_POSINF realRound 2.5 is 3.0
- **Poly/ML** &mdash; Real32.realRound depends on the rounding mode: it is floor (x + 0.5), or ceil (x - 0.5) for an even number and a half, in binary32, and the sum is rounded in the mode that is set (libpolyml/reals.cpp, PolyRealFRound), so that the greatest binary32 below one half gives 1 and 2^23 + 1 gives 2^23 + 2

</details>

<details><summary>Tests (25)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `down` &middot; `up` &middot; `negative-down` &middot; `negative-up` &middot; `tie-half` &middot; `tie-one-and-half` &middot; `tie-two-and-half` &middot; `tie-three-and-half` &middot; `tie-negative` &middot; `tie-negative-odd` &middot; `just-below-half` &middot; `large-odd` &middot; `large-odd-negative` &middot; `just-below-half-negative` &middot; `huge` &middot; `posInf` &middot; `negInf` &middot; `nan` &middot; `negzero-sign` &middot; `law-nearest` &middot; `*` &middot; `law-every-mode`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `tie-to-even` &middot; `tie-up` &middot; `*`

</details>

### <a name="val-floor"></a>`floor`

```sml
val floor : real -> int
```

`floor x` is the largest whole number that is not greater than `x`, as an `int`.

**Raises** [`Overflow`](../sig/GENERAL.md#exn-overflow) if that number is outside the range of [`Int.int`](../sig/INTEGER.md#type-int);
[`Domain`](../sig/GENERAL.md#exn-domain) if `x` is a NaN.

**Example** `floor ~1.5 = ~2`

> **Implementation** `Real.floor/at-the-ends-of-int`. An `int` has 63 bits and
> a real 53, so near the ends of `int` not every integer is a real. `fromInt maxInt` is 2^62, which is one more than `maxInt`, and [`floor`](#val-floor) of it raises
> [`Overflow`](../sig/GENERAL.md#exn-overflow); the largest real that [`floor`](#val-floor), [`ceil`](#val-ceil), [`trunc`](#val-trunc) and [`round`](#val-round)
> take is 2^62 - 512. `minInt` is a real, and `minInt - 0.5` is `minInt`
> itself, so all four give `minInt` for it.

**Example** `(floor (fromInt (valOf Int.maxInt)) handle Overflow => 0) = 0`

**Example** `floor (fromInt (valOf Int.minInt)) = valOf Int.minInt`

Also in the [top-level environment](../top-level.md): `floor`.

<details><summary>Other implementations (3)</summary>

- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; floor, ceil, trunc and round do not raise Overflow for a real above maxInt; the result wraps around
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil and trunc of minInt (and of minInt - 0.5) give maxInt: floor accepts reals up to 2^62 + 2048, and its tagging wraps them around (docs/bugreport/smlnj/Real.ceil)
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil of the largest real below 2^62, an integer, is one less than it: ceil is \~1 - floor (\~(x + 1.0)), and x + 1.0 rounds (docs/bugreport/smlnj/Real.ceil)

</details>

<details><summary>Tests (20)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `positive` &middot; `negative` &middot; `integral` &middot; `negzero` &middot; `small-negative` &middot; `toplevel` &middot; `large-negative` &middot; `Overflow-posInf` (raises Overflow) &middot; `Overflow-negInf` (raises Overflow) &middot; `Domain-nan` (raises Domain) &middot; `Overflow-above-maxInt` &middot; `Overflow-below-minInt` &middot; `Overflow-huge` &middot; `minInt` &middot; `near-maxInt` &middot; `maxInt-plus-half` &middot; `Overflow-minInt-minus-half` &middot; `law-agrees-with-realFloor`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `negative` &middot; `Overflow-inf` (raises Overflow)

</details>

### <a name="val-ceil"></a>`ceil`

```sml
val ceil : real -> int
```

`ceil x` is the smallest whole number that is not less than `x`, as an `int`.

**Raises** [`Overflow`](../sig/GENERAL.md#exn-overflow) if it does not fit; [`Domain`](../sig/GENERAL.md#exn-domain) if `x` is a NaN.

**Example** `ceil ~1.5 = ~1`

Also in the [top-level environment](../top-level.md): `ceil`.

<details><summary>Other implementations (6)</summary>

- **SML/NJ** &mdash; Real.ceil minPos is 0: ceil is \~1 - floor (\~(x + 1.0)), which is one too small whenever x + 1.0 rounds (docs/bugreport/smlnj/Real.ceil)
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; floor, ceil, trunc and round do not raise Overflow for a real above maxInt; the result wraps around
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil and trunc of minInt (and of minInt - 0.5) give maxInt: floor accepts reals up to 2^62 + 2048, and its tagging wraps them around (docs/bugreport/smlnj/Real.ceil)
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil of the largest real below 2^62, an integer, is one less than it: ceil is \~1 - floor (\~(x + 1.0)), and x + 1.0 rounds (docs/bugreport/smlnj/Real.ceil)
- **MLKit** &mdash; ceil of 2^62, the first real above maxInt, is minInt, not Overflow: the runtime compares with maxInt written as a double, which is 2^62
- **MLKit** &mdash; ceil of minInt = \~2^62 (and of minInt - 0.5, the same real) raises Overflow: the runtime compares with minInt - 1.0, which rounds to minInt

</details>

<details><summary>Tests (16)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `positive` &middot; `negative` &middot; `integral` &middot; `small-positive` &middot; `negative-fraction` &middot; `toplevel` &middot; `Overflow-posInf` (raises Overflow) &middot; `Overflow-negInf` (raises Overflow) &middot; `Domain-nan` (raises Domain) &middot; `Overflow-above-maxInt` &middot; `Overflow-below-minInt` &middot; `minInt` &middot; `minInt-minus-half` &middot; `near-maxInt` &middot; `Overflow-maxInt-plus-half`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `negative`

</details>

### <a name="val-trunc"></a>`trunc`

```sml
val trunc : real -> int
```

`trunc x` is `x` rounded towards zero, as an `int`.

**Raises** [`Overflow`](../sig/GENERAL.md#exn-overflow) if it does not fit; [`Domain`](../sig/GENERAL.md#exn-domain) if `x` is a NaN.

**Example** `trunc ~1.5 = ~1`

Also in the [top-level environment](../top-level.md): `trunc`.

<details><summary>Other implementations (4)</summary>

- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; floor, ceil, trunc and round do not raise Overflow for a real above maxInt; the result wraps around
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil and trunc of minInt (and of minInt - 0.5) give maxInt: floor accepts reals up to 2^62 + 2048, and its tagging wraps them around (docs/bugreport/smlnj/Real.ceil)
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil of the largest real below 2^62, an integer, is one less than it: ceil is \~1 - floor (\~(x + 1.0)), and x + 1.0 rounds (docs/bugreport/smlnj/Real.ceil)
- **MLKit** &mdash; trunc of minInt = \~2^62 (and of minInt - 0.5, the same real) raises Overflow: the runtime compares with minInt - 1.0, which rounds to minInt

</details>

<details><summary>Tests (14)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `positive` &middot; `negative` &middot; `fraction` &middot; `toplevel` &middot; `Overflow-posInf` (raises Overflow) &middot; `Overflow-negInf` (raises Overflow) &middot; `Domain-nan` (raises Domain) &middot; `Overflow-above-maxInt` &middot; `Overflow-below-minInt` &middot; `minInt` &middot; `minInt-minus-half` &middot; `near-maxInt` &middot; `maxInt-plus-half`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `negative`

</details>

### <a name="val-round"></a>`round`

```sml
val round : real -> int
```

`round x` is `x` rounded to the nearest whole number, ties to even, as an `int`.

**Raises** [`Overflow`](../sig/GENERAL.md#exn-overflow) if it does not fit; [`Domain`](../sig/GENERAL.md#exn-domain) if `x` is a NaN.

**Example** `round 2.5 = 2`

**Example** `round 3.5 = 4`

Also in the [top-level environment](../top-level.md): `round`.

<details><summary>Other implementations (10)</summary>

- **SML/NJ (64-bit), SML/NJ development** &mdash; round is floor (x + 0.5), or ceil (x - 0.5) where that is odd, and the sums are rounded in the rounding mode that is set (smlnj/init/pervasive.sml): round (2^52 + 1) is 2^52 + 2 to nearest and 2^52 under TO\_NEGINF
- **SML/NJ (64-bit), SML/NJ development** &mdash; under TO\_POSINF round 2^53 is 2^53 + 2: round is floor (x + 0.5), and x + 0.5 rounds up
- **SML/NJ** &mdash; round (0.5 + 2^\~53) is 0, not 1: floor (x + 0.5) is 1, since x + 0.5 rounds to 1 (but under TO\_POSINF), and being odd gives way to ceil (x - 0.5), which is 0, ceil being \~1 - floor (\~(x - 0.5 + 1.0)) and the sum rounding to 1 (docs/bugreport/smlnj/Real.ceil)
- **SML/NJ (32-bit)** &mdash; Real.round (minInt - 0.5) raises Overflow although the tie rounds to the even minInt: round computes ceil (x - 0.5), which is out of range (docs/bugreport/smlnj/Real.ceil)
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; floor, ceil, trunc and round do not raise Overflow for a real above maxInt; the result wraps around
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil and trunc of minInt (and of minInt - 0.5) give maxInt: floor accepts reals up to 2^62 + 2048, and its tagging wraps them around (docs/bugreport/smlnj/Real.ceil)
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil of the largest real below 2^62, an integer, is one less than it: ceil is \~1 - floor (\~(x + 1.0)), and x + 1.0 rounds (docs/bugreport/smlnj/Real.ceil)
- **MLKit** &mdash; round is floor (x + 0.5), or floor x where x + 0.5 is whole and floor x even, and x + 0.5 is rounded in the rounding mode that is set (lib/mlkit/basis/Real.sml): round (2^52 + 1) is 2^52 + 2 and round \~(2^52 + 1) is \~2^52 to nearest
- **MLKit** &mdash; round (0.5 + 2^\~53) is 0, not 1: x + 0.5 rounds to 1 (but under TO\_POSINF), which round takes for a tie, and floor x is 0, which is even
- **MLKit** &mdash; under TO\_POSINF round (2^62 - 512) is minInt: x + 0.5 rounds up to 2^62, whose floor wraps around (as ceil's does: Real.ceil/Overflow-above-maxInt)

</details>

<details><summary>Tests (40)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `down` &middot; `up` &middot; `negative` &middot; `tie-half` &middot; `tie-one-and-half` &middot; `tie-two-and-half` &middot; `tie-three-and-half` &middot; `tie-negative-half` &middot; `tie-negative` &middot; `tie-negative-odd` &middot; `just-below-half` &middot; `just-below-half-negative` &middot; `toplevel` &middot; `large` &middot; `Overflow-posInf` (raises Overflow) &middot; `Overflow-negInf` (raises Overflow) &middot; `Domain-nan` (raises Domain) &middot; `Overflow-above-maxInt` &middot; `Overflow-below-minInt` &middot; `Overflow-negative-huge` &middot; `minInt` &middot; `minInt-minus-half-tie-to-even` &middot; `near-maxInt` &middot; `Overflow-maxInt-plus-half-tie-to-even` &middot; `large-odd` &middot; `large-odd-negative` &middot; `large-tie-to-even` &middot; `large-tie-to-even-below` &middot; `two-to-the-53` &middot; `two-to-the-53-negative` &middot; `law-halves-to-even` &middot; `*` &middot; `Overflow-*` &middot; `Overflow-*` (raises Overflow) &middot; `Domain-*` (raises Domain) &middot; `law-every-mode` &middot; `tie-to-even`

For `LargeReal`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `tie-to-even`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `tie-to-even` &middot; `Domain-nan` (raises Domain) &middot; `*`

</details>

### <a name="val-toint"></a>`toInt`

```sml
val toInt : IEEEReal.rounding_mode -> real -> int
```

`toInt mode x` is `x` rounded to an `int` in the given rounding mode.

**Raises** [`Overflow`](../sig/GENERAL.md#exn-overflow) if it does not fit; [`Domain`](../sig/GENERAL.md#exn-domain) if `x` is a NaN.

**Example** `toInt IEEEReal.TO_NEAREST 2.5 = 2`

<details><summary>Other implementations (5)</summary>

- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; floor, ceil, trunc and round do not raise Overflow for a real above maxInt; the result wraps around
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil and trunc of minInt (and of minInt - 0.5) give maxInt: floor accepts reals up to 2^62 + 2048, and its tagging wraps them around (docs/bugreport/smlnj/Real.ceil)
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil of the largest real below 2^62, an integer, is one less than it: ceil is \~1 - floor (\~(x + 1.0)), and x + 1.0 rounds (docs/bugreport/smlnj/Real.ceil)
- **MLKit** &mdash; toInt TO\_POSINF is ceil, which gives minInt for 2^62 instead of raising Overflow
- **MLKit** &mdash; toInt TO\_POSINF and TO\_ZERO are ceil and trunc, which raise Overflow for minInt = \~2^62

</details>

<details><summary>Tests (17)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `TO_NEGINF-positive` &middot; `TO_NEGINF-negative` &middot; `TO_POSINF-positive` &middot; `TO_POSINF-negative` &middot; `TO_ZERO-positive` &middot; `TO_ZERO-negative` &middot; `TO_NEAREST-down` &middot; `TO_NEAREST-up` &middot; `TO_NEAREST-tie-even` &middot; `TO_NEAREST-tie-odd` &middot; `TO_NEAREST-tie-negative` &middot; `*` &middot; `Overflow-*` (raises Overflow) &middot; `Domain-*` (raises Domain) &middot; `Overflow-*` &middot; `law-equivalences`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `TO_NEGINF` &middot; `TO_NEAREST`

</details>

### <a name="val-tolargeint"></a>`toLargeInt`

```sml
val toLargeInt : IEEEReal.rounding_mode -> real -> LargeInt.int
```

`toLargeInt mode x` is `x` rounded to a [`LargeInt.int`](../sig/INTEGER.md#type-int) in the given rounding mode.

Where [`LargeInt`](../str/IntInf.md) has no bounds this loses nothing, however large `x` is.

**Raises** [`Overflow`](../sig/GENERAL.md#exn-overflow) if `x` is an infinity, or if the result does not fit
a bounded [`LargeInt.int`](../sig/INTEGER.md#type-int); [`Domain`](../sig/GENERAL.md#exn-domain) if `x` is a NaN.

<details><summary>Other implementations (5)</summary>

- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; floor, ceil, trunc and round do not raise Overflow for a real above maxInt; the result wraps around
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil and trunc of minInt (and of minInt - 0.5) give maxInt: floor accepts reals up to 2^62 + 2048, and its tagging wraps them around (docs/bugreport/smlnj/Real.ceil)
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil of the largest real below 2^62, an integer, is one less than it: ceil is \~1 - floor (\~(x + 1.0)), and x + 1.0 rounds (docs/bugreport/smlnj/Real.ceil)
- **MLKit** &mdash; toLargeInt rounds the magnitude of a negative real in the mode given, so that TO\_NEGINF and TO\_POSINF are exchanged for it: toLargeInt TO\_NEGINF \~2.5 is \~2
- **MLKit** &mdash; toLargeInt rounds the magnitude of a negative real in the mode given, so that TO\_NEGINF and TO\_POSINF disagree with floor and ceil on negative reals

</details>

<details><summary>Tests (22)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `TO_NEGINF-positive` &middot; `TO_NEGINF-negative` &middot; `TO_POSINF-positive` &middot; `TO_POSINF-negative` &middot; `TO_ZERO-positive` &middot; `TO_ZERO-negative` &middot; `TO_NEAREST-tie-even` &middot; `TO_NEAREST-tie-odd` &middot; `TO_NEAREST-tie-negative` &middot; `TO_NEAREST-up` &middot; `ten-to-the-20th` &middot; `two-to-the-100th` &middot; `negative-two-to-the-200th` &middot; `two-to-the-1000th` &middot; `large-with-fraction` &middot; `Overflow-*` (raises Overflow) &middot; `Domain-*` (raises Domain) &middot; `law-agrees-with-toInt` &middot; `huge-maxFinite` &middot; `huge-negative-two-to-the-1023rd`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `maxFinite` &middot; `Overflow-inf` (raises Overflow)

</details>

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : int -> real
```

`fromInt i` is `i` as a real, rounded in the current rounding mode when the type cannot hold it exactly.

The top-level [`real`](#type-real) is this function.

**Example** `toString (fromInt ~7) = "~7"`

Also in the [top-level environment](../top-level.md): `real`.

<details><summary>Other implementations (1)</summary>

- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil and trunc of minInt (and of minInt - 0.5) give maxInt: floor accepts reals up to 2^62 + 2048, and its tagging wraps them around (docs/bugreport/smlnj/Real.ceil)

</details>

<details><summary>Tests (14)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `TO_POSINF-rounds-up` &middot; `TO_NEGINF-negative-rounds-down` &middot; `zero` &middot; `positive` &middot; `negative` &middot; `large` &middot; `large-negative` &middot; `toplevel-real` &middot; `maxInt` &middot; `minInt` &middot; `law-round-trip`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `exact` &middot; `tie-to-even-down` &middot; `tie-to-even-up`

</details>

### <a name="val-fromlargeint"></a>`fromLargeInt`

```sml
val fromLargeInt : LargeInt.int -> real
```

`fromLargeInt i` is `i` as a real, rounded once in the current rounding mode when the type cannot hold it exactly.

A magnitude beyond [`maxFinite`](#val-maxfinite) gives an infinity of the sign of `i`.

> **Reading** `Real.fromLargeInt/tie-rounds-to-even-down`. The current
> rounding mode is used; under the default one a value exactly between two
> reals goes to the one whose last digit is even, and the digits that are
> dropped decide the rest.

<details><summary>Other implementations (6)</summary>

- **SML/NJ (32-bit)** &mdash; Real.fromLargeInt (2^100 + 2^47 + 1) rounds down to 2^100: it adds the top three 30-bit digits in floating point, rounding twice, and drops the rest (docs/bugreport/smlnj/Real.fromLargeInt)
- **MLKit** &mdash; fromLargeInt adds up the reals of 30-bit parts, rounding at each step: 2^100 + 2^47 + 1 becomes 2^100, not 2^100 + 2^48
- **SML/NJ** &mdash; fromLargeInt rounds the magnitude in the current rounding mode and negates it: under TO\_NEGINF \~(2^53 + 1) is \~2^53, not \~(2^53 + 2) ("the current rounding mode is used to determine the resulting value") (docs/bugreport/smlnj/Real.fromLargeInt)
- **MLKit** &mdash; fromLargeInt rounds the magnitude in the current rounding mode and negates it: under TO\_NEGINF \~(2^53 + 1) is \~2^53, not \~(2^53 + 2) ("the current rounding mode is used to determine the resulting value")
- **Poly/ML 5.9.2** &mdash; fromLargeInt rounds to binary64 and then to binary32: 2^60 + 2^36 + 1 becomes 2^60, not 2^60 + 2^37
- **Poly/ML** &mdash; a negative number beyond the largest real is rounded as its absolute value is, so towards the wrong infinity in the modes TO\_POSINF and TO\_NEGINF

</details>

<details><summary>Tests (24)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `TO_POSINF-rounds-up` &middot; `TO_NEGINF-rounds-down` &middot; `TO_NEGINF-negative-rounds-down` &middot; `TO_ZERO-negative` &middot; `*` &middot; `zero` &middot; `positive` &middot; `negative` &middot; `ten-to-the-20th` &middot; `two-to-the-100th` &middot; `negative-two-to-the-1000th` &middot; `tie-rounds-to-even-down` &middot; `tie-rounds-to-even-up` &middot; `sticky-bit` &middot; `tie-without-sticky-bit` &middot; `maxFinite` &middot; `too-large-is-posInf` &middot; `too-small-is-negInf` &middot; `two-to-the-1024th-is-posInf`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `rounds-once` &middot; `negative` &middot; `overflow` &middot; `TO_POSINF-negative` &middot; `TO_POSINF-negative-beyond`

</details>

### <a name="val-tolarge"></a>`toLarge`

```sml
val toLarge : real -> LargeReal.real
```

`toLarge x` is `x` as a [`LargeReal.real`](#type-real), which loses nothing.

<details><summary>Tests (7)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `basic` &middot; `negative` &middot; `negzero` &middot; `posInf` &middot; `negInf` &middot; `nan`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `tenth`

</details>

### <a name="val-fromlarge"></a>`fromLarge`

```sml
val fromLarge : IEEEReal.rounding_mode -> LargeReal.real -> real
```

`fromLarge mode x` is the number of this type nearest to `x`, rounded in the given mode.

> **Reading** `LargeReal/at-least-Real`. [`LargeReal`](../str/Real.md) is at least as wide as
> [`Real`](../str/Real.md), so this rounds only where it is wider.

<details><summary>Tests (10)</summary>

For `Real`, in [tests/basis/real.sml](../../../../tests/basis/real.sml): `*` &middot; `law-inverts-toLarge`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `TO_NEAREST` &middot; `TO_ZERO` &middot; `TO_POSINF` &middot; `TO_NEGINF-negative` &middot; `overflow-TO_ZERO` &middot; `overflow-TO_NEAREST` &middot; `underflow` &middot; `subnormal`

</details>

## Text

### <a name="val-fmt"></a>`fmt`

```sml
val fmt : StringCvt.realfmt -> real -> string
```

`fmt spec x` is the text of `x` in the given notation.

[`StringCvt.SCI`](../sig/STRING_CVT.md#con-sci), `FIX` and `GEN` take a number of digits, and `EXACT`
writes as many as are needed to read the same number back. An infinity
is `"inf"` or `"~inf"` and a NaN is `"nan"`.

`SCI` and `FIX` write 6 digits after the point where the number is
`NONE`, and no point at all for `SOME 0`; `GEN` writes at most 12
significant digits where it is `NONE`.

**Raises** [`Size`](../sig/GENERAL.md#exn-size) if `SCI` or `FIX` is given a negative number of digits,
or `GEN` fewer than 1. The specification says this happens "when
`fmt spec` is evaluated", before a real is given, so a partial
application already raises.

> **Reading** `Real.fmt/SCI-negzero`. A negative zero is written with its
> sign, because the formats are described as `[~]?` and [`signBit`](#val-signbit) is set;
> MLton leaves the sign out.

> **Reading** `Real.fmt/GEN-integral-one`. In `GEN`, a number with no
> fractional part is written without a point, as C's `gcvt` does, and the
> shorter of the scientific and the fixed form is taken, a tie going to
> the fixed one: `fmt (GEN NONE) 1.0` is `"1"` and `fmt (GEN NONE) 1000.0`
> is `"1E3"`.

> **Reading** `Real.fmt/in-the-rounding-mode`. The page does not say how the
> digits are rounded: they are in the rounding mode in force, as those of
> the number with its sign, so that `FIX (SOME 1)` of `~1.25` in
> [`IEEEReal.TO_POSINF`](../sig/IEEE_REAL.md#con-to_posinf) is `"~1.2"`. `EXACT` is [`toDecimal`](#val-todecimal)'s.

**Example** `fmt (StringCvt.FIX (SOME 2)) 3.14159 = "3.14"`

**Example** `fmt (StringCvt.SCI (SOME 2)) 1234.5 = "1.23E3"`

**Example** `fmt (StringCvt.GEN (SOME 3)) 1234.5 = "1230"`

**Example** `fmt (StringCvt.GEN (SOME 4)) 123456.0 = "123500"`, for the
digits beyond the four become zeros where the fixed form is the shorter.

**Example** `fmt StringCvt.EXACT 0.1 = "0.1"`, which is `fmt StringCvt.EXACT 0.1 = IEEEReal.toString (toDecimal 0.1)`.

<details><summary>Other implementations (11)</summary>

- **MLton** &mdash; another reading of the specification: SCI, FIX and GEN print \~0.0 without its sign; the test takes the reading of SML/NJ and Poly/ML, "\~0.0"
- **Poly/ML** &mdash; GEN prints integral values with ".0" ("1.0")
- **Poly/ML** &mdash; GEN does not choose the shorter of the two notations ("0.001", "10000000000.0", "1.235E5")
- **SML/NJ** &mdash; GEN (SOME 17) 0.1 is "0.1": at most 15 significant digits are produced
- **SML/NJ** &mdash; GEN does not choose the shorter notation and pads the exponent to two digits ("0.001", "\~1.5E\~07")
- **SML/NJ (32-bit)** &mdash; fromString reads some of the digits fmt EXACT writes one ulp high: it rounds with Word64 shifts, which the 32-bit build gets wrong for a shift by 0 (docs/bugreport/smlnj/Word64/shifts-and-negation; smlnj/legacy\#373)
- **SML/NJ** &mdash; fmt of minPos prints the digits of the shortest representation, 5E\~324, padded with zeros instead of the digits asked for
- **Poly/ML 5.9.2** &mdash; fmt StringCvt.EXACT of a zero is "0.0E1", not "0.0"
- **MLKit** &mdash; fmt (GEN \_) is C's %g with ".0" added to an integral result: integral values print with ".0" ("1.0", "\~0.0"), and 9.6 at one digit is "1E1", not "10"
- **MLKit** &mdash; fmt (GEN \_) is C's %g: it chooses the notation by the exponent, not the shorter one ("0.001", "10000000000.0", "1.235E5"), and adds ".0" to an integral value
- **MLton** &mdash; another reading of the specification: the digits of a negative number are rounded as those of its absolute value; the test takes the rounding mode to be of the number with its sign (Real.fmt/in-the-rounding-mode)

</details>

<details><summary>Tests (119)</summary>

For `Real`, in [tests/basis/real\_fmt.sml](../../../../tests/basis/real_fmt.sml): `SCI-default-one` &middot; `SCI-default-zero` &middot; `SCI-default-rounds` &middot; `SCI-default-negative` &middot; `SCI-two-digits` &middot; `SCI-zero-digits` &middot; `SCI-zero-digits-one` &middot; `SCI-zero-digits-zero` &middot; `SCI-zero-digits-rounds` &middot; `SCI-negative-exponent` &middot; `SCI-negative-both` &middot; `SCI-pads-with-zeros` &middot; `SCI-ten-digits` &middot; `SCI-twenty-digits` &middot; `SCI-carry` &middot; `SCI-carry-zero-digits` &middot; `SCI-power-of-ten` &middot; `SCI-small-power-of-ten` &middot; `SCI-large-exponent` &middot; `SCI-maxFinite` &middot; `SCI-minPos` &middot; `SCI-minNormalPos` &middot; `FIX-default-one` &middot; `FIX-default-zero` &middot; `FIX-default-rounds` &middot; `FIX-default-negative` &middot; `FIX-zero-digits` &middot; `FIX-zero-digits-rounds-up` &middot; `FIX-zero-digits-rounds-down` &middot; `FIX-zero-digits-negative` &middot; `FIX-zero-digits-fraction-up` &middot; `FIX-zero-digits-fraction-down` &middot; `FIX-zero-digits-zero` &middot; `FIX-one-digit` &middot; `FIX-pads-with-zeros` &middot; `FIX-integral` &middot; `FIX-exact-fraction` &middot; `FIX-power-of-ten` &middot; `FIX-ten-to-the-20th` &middot; `FIX-rounds-to-zero` &middot; `FIX-small` &middot; `FIX-carry` &middot; `FIX-carry-adds-digit` &middot; `FIX-carry-zero-digits` &middot; `FIX-twenty-digits` &middot; `FIX-exact-binary-fraction` &middot; `FIX-exact-binary-fraction-rounded` &middot; `FIX-minPos` &middot; `GEN-half` &middot; `GEN-eighth` &middot; `GEN-negative` &middot; `GEN-nine-digits` &middot; `GEN-tenth` &middot; `GEN-third` &middot; `GEN-two-thirds` &middot; `GEN-pi` &middot; `GEN-notation-hundredth` &middot; `GEN-notation-thousandth` &middot; `GEN-notation-small-tie` &middot; `GEN-notation-small-scientific` &middot; `GEN-notation-large` &middot; `GEN-notation-large-fraction` &middot; `GEN-notation-large-mantissa` &middot; `GEN-notation-huge` &middot; `GEN-notation-tiny` &middot; `GEN-notation-negative` &middot; `GEN-maxFinite` &middot; `GEN-minPos` &middot; `GEN-five-digits` &middot; `GEN-two-digits` &middot; `GEN-no-trailing-zeros` &middot; `GEN-notation-one-digit` &middot; `GEN-seventeen-digits` &middot; `GEN-sixteen-digits` &middot; `GEN-integral-one` &middot; `GEN-integral-zero` &middot; `GEN-integral-negative` &middot; `GEN-integral-hundred` &middot; `GEN-integral-five-digits` &middot; `GEN-integral-rounded` &middot; `GEN-integral-carry` &middot; `GEN-notation-thousand` &middot; `GEN-notation-tie-is-fixed` &middot; `GEN-notation-padded` &middot; `GEN-notation-padded-integer` &middot; `EXACT-half` &middot; `EXACT-quarter` &middot; `EXACT-one` &middot; `EXACT-tenth` &middot; `EXACT-negative` &middot; `EXACT-six-digits` &middot; `EXACT-negative-exponent` &middot; `EXACT-sixteenth` &middot; `EXACT-power-of-ten` &middot; `EXACT-maxFinite` &middot; `EXACT-zero` &middot; `EXACT-negzero` &middot; `*` &middot; `SCI-negzero` &middot; `FIX-negzero` &middot; `GEN-integral-negzero` &middot; `Size-SCI-negative` (raises Size) &middot; `Size-FIX-negative` (raises Size) &middot; `Size-GEN-zero` (raises Size) &middot; `Size-GEN-negative` (raises Size) &middot; `Size-SCI-infinite-argument` (raises Size) &middot; `Size-SCI-when-spec-is-evaluated` (raises Size) &middot; `Size-FIX-when-spec-is-evaluated` (raises Size) &middot; `Size-GEN-when-spec-is-evaluated` (raises Size) &middot; `GEN-one-is-valid` &middot; `EXACT-law-fromString-inverts` &middot; `law-FIX-of-integers` &middot; `law-EXACT-is-IEEEReal.toString-of-toDecimal`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `SCI` &middot; `FIX` &middot; `GEN-20` &middot; `EXACT-shortest` &middot; `EXACT-maxFinite` &middot; `Size-GEN-0` (raises Size)

</details>

### <a name="val-tostring"></a>`toString`

```sml
val toString : real -> string
```

`toString x` is the text of `x` in the general notation with the default number of digits.

**Law** `toString x = fmt (StringCvt.GEN NONE) x` (for every `x : real`)

**Example** `toString 1.0 = "1"`

**Example** `toString ~1.5E~5 = "~1.5E~5"`

<details><summary>Other implementations (4)</summary>

- **Poly/ML** &mdash; toString prints integral values with ".0" ("1.0")
- **Poly/ML** &mdash; toString does not choose the shorter of the two notations ("10000000000.0", "0.000125")
- **MLKit** &mdash; toString is C's %.12g with ".0" added to an integral result ("1.0")
- **MLKit** &mdash; toString is C's %.12g: it chooses the notation by the exponent, not the shorter one ("10000000000.0", "0.000125")

</details>

<details><summary>Tests (17)</summary>

For `Real`, in [tests/basis/real\_fmt.sml](../../../../tests/basis/real_fmt.sml): `half` &middot; `negative` &middot; `twelve-digits` &middot; `nine-digits` &middot; `notation-large` &middot; `notation-small` &middot; `maxFinite` &middot; `posInf` &middot; `negInf` &middot; `nan` &middot; `integral-one` &middot; `integral-zero` &middot; `integral-negative` &middot; `law-is-fmt-GEN-NONE`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `tenth` &middot; `third` &middot; `negInf`

</details>

### <a name="val-scan"></a>`scan`

```sml
val scan : (char, 'a) StringCvt.reader -> (real, 'a) StringCvt.reader
```

`scan getc strm` reads a real from `strm`.

It skips initial white space and then takes an optional sign and either
a decimal numeral with an optional point and exponent, or one of the
words `inf`, `infinity` and `nan` in any case. The answer is
`SOME (x, rest)`, or `NONE` when no numeral is there.

A numeral whose value is too large becomes an infinity and one too small
a zero; nothing is raised. A numeral that no real holds exactly is
rounded as [`fromString`](#val-fromstring) rounds it.

> **Reading** `Real.scan/what-is-left-in-the-stream`. A point needs a digit
> after it, and so does the `E` of an exponent with its sign: what does not
> complete is left in the stream. `"1."` gives 1.0 and leaves the point,
> `"1E~"` gives 1.0 and leaves `E~`, and `"."`, `"~."` and `".E1"` give
> `NONE`. Of the words the longest is tried first, so that `"infinit"` gives
> infinity and leaves `init`.

> **Erratum** `REAL/scan-grammar-grouping`. The grammars of [`scan`](#val-scan) and of the
> formats of [`StringCvt.realfmt`](../sig/STRING_CVT.md#type-realfmt) lost their grouping on the pages. They are
> read as `[+~-]?([0-9]+(\.[0-9]+)? | \.[0-9]+)([eE][+~-]?[0-9]+)?`, so that
> the sign belongs to every alternative and the exponent may follow either.

**Example** `Option.map (fn (r, rest) => (toString r, Substring.string rest)) (scan Substring.getc (Substring.full "1.")) = SOME ("1", ".")`

<details><summary>Other implementations (1)</summary>

- **SML/NJ** &mdash; scan consumes a decimal point that no digit follows ("1." leaves "", "1.E5" is 1E5)

</details>

<details><summary>Tests (25)</summary>

For `Real`, in [tests/basis/real\_fmt.sml](../../../../tests/basis/real_fmt.sml): `all` &middot; `rest` &middot; `rest-space` &middot; `none` &middot; `empty` &middot; `point-without-digits` &middot; `point-then-exponent` &middot; `second-point` &middot; `exponent-without-digits` &middot; `exponent-sign-without-digits` &middot; `exponent-letter` &middot; `after-exponent-point` &middot; `after-exponent-letter` &middot; `hexadecimal-is-zero` &middot; `sign-after-number` &middot; `nonfinite-infinity-all` &middot; `nonfinite-infinity-rest` &middot; `nonfinite-inf-rest` &middot; `nonfinite-infinit` &middot; `nonfinite-nan-rest` &middot; `no-number` &middot; `bare-point` &middot; `TO_NEGINF-negative`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `rest` &middot; `inf`

</details>

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : string -> real option
```

`fromString s` is the real that the text `s` begins with, or `NONE`.

**Law** `fromString s = StringCvt.scanString scan s` (for every `s : string`)

> **Reading** `Real.fromString/TO_NEGINF-negative`. The numeral is rounded in
> the rounding mode that is in force, as in MLton and in C's `strtod`;
> SML/NJ and Poly/ML always round to nearest. [`Real32.fromString`](#val-fromstring) rounds
> once, straight to binary32, and not first to binary64.

**Example** `Option.map toString (fromString ".5e1x") = SOME "5"`

<details><summary>Other implementations (8)</summary>

- **SML/NJ** &mdash; scan skips only space, tab and newline, not the other Char.isSpace characters (\\r, \\v, \\f)
- **SML/NJ** &mdash; scan is not correctly rounded (long digit strings, minNormalPos, 2^53 + 1 + epsilon), and no format gives the 17 digits of a round trip
- **Poly/ML 5.9.2** &mdash; fromString of 2^53 + 1 + 10^-21 gives 2^53, not 2^53 + 2, as if the digits stopped at the tie 2^53 + 1
- **SML/NJ, Poly/ML 5.9.2** &mdash; another reading of the specification: fromString rounds to nearest in every rounding mode; the test takes MLton's reading (and C's), that a numeral is rounded in the current mode
- **SML/NJ (32-bit)** &mdash; fromString "1.5e\~2" is not the real nearest 0.015: it rounds with Word64 shifts, which the 32-bit build gets wrong for a shift by 0 (docs/bugreport/smlnj/Word64/shifts-and-negation; smlnj/legacy\#373); under xc1 through the shim's real\_from\_string, which is the host's Real.fromString
- **Poly/ML 5.9.2** &mdash; fromString "3.4028236e38", beyond maxFinite by more than half a spacing, is 2^127 instead of an infinity
- **Poly/ML 5.9.2** &mdash; fromString rounds a number just above half of minPos to zero
- **Poly/ML 5.9.2** &mdash; another reading of the specification: fromString rounds to nearest in every rounding mode; the test takes MLton's reading, that a numeral is rounded in the current mode

</details>

<details><summary>Tests (80)</summary>

For `Real`, in [tests/basis/real\_fmt.sml](../../../../tests/basis/real_fmt.sml): `basic` &middot; `integer` &middot; `zero` &middot; `leading-zeros` &middot; `exact-many-digits` &middot; `tilde` &middot; `minus` &middot; `plus` &middot; `negative-zero` &middot; `minus-zero` &middot; `no-integer-part` &middot; `negative-no-integer-part` &middot; `exponent` &middot; `lowercase-exponent` &middot; `tilde-exponent` &middot; `minus-exponent` &middot; `plus-exponent` &middot; `fraction-and-exponent` &middot; `exponent-leading-zeros` &middot; `zero-exponent` &middot; `small` &middot; `leading-space` &middot; `leading-whitespace` &middot; `trailing-text` &middot; `trailing-space` &middot; `empty` &middot; `only-whitespace` &middot; `letters` &middot; `bare-point` &middot; `only-sign` &middot; `only-exponent` &middot; `bare-point-exponent` &middot; `two-signs` &middot; `sign-then-space` &middot; `nonfinite-inf` &middot; `nonfinite-infinity` &middot; `nonfinite-inf-uppercase` &middot; `nonfinite-infinity-mixed-case` &middot; `nonfinite-tilde-inf` &middot; `nonfinite-minus-infinity` &middot; `nonfinite-plus-inf` &middot; `nonfinite-whitespace-inf` &middot; `nonfinite-nan` &middot; `nonfinite-nan-mixed-case` &middot; `nonfinite-tilde-nan` &middot; `nonfinite-plus-nan` &middot; `in` &middot; `na` &middot; `too-large` &middot; `too-large-negative` &middot; `too-large-digits` &middot; `too-small` &middot; `too-small-negative` &middot; `huge-exponent` &middot; `huge-negative-exponent` &middot; `huge-exponent-of-zero` &middot; `exact-maxFinite` &middot; `exact-minPos` &middot; `exact-minNormalPos` &middot; `exact-subnormal-long-form` &middot; `exact-round-half-even` &middot; `exact-round-above-half` &middot; `law-is-scanString-scan` &middot; `law-inverts-toString-to-12-digits` &middot; `exact-law-inverts-fmt-SCI-16` &middot; `exact-law-inverts-fmt-GEN-17` &middot; `TO_NEGINF-negative` &middot; `TO_POSINF-negative` &middot; `TO_ZERO-negative` &middot; `TO_NEGINF-positive`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `tenth` &middot; `rounded-once` &middot; `overflow` &middot; `largest` &middot; `above-half-minPos` &middot; `underflow` &middot; `negative` &middot; `NONE` &middot; `TO_NEGINF` &middot; `TO_POSINF-negative`

</details>

### <a name="val-todecimal"></a>`toDecimal`

```sml
val toDecimal : real -> IEEEReal.decimal_approx
```

`toDecimal x` is the shortest decimal number that reads back as `x`.

[`IEEEReal.toString`](../sig/IEEE_REAL.md#val-tostring) turns the result into text, and [`fromDecimal`](#val-fromdecimal) turns
it into `x` again. The conversion rounds to nearest, whatever rounding
mode is in force. For a zero, an infinity or a NaN the digits are none
and the exponent 0; the sign and the class are those of `x` in every
case.

> **Reading** `Real.toDecimal/shortest-digits`. The digits are the fewest
> that [`fromDecimal`](#val-fromdecimal) reads back as the same real, not the exact expansion,
> which every real has and which is long: `toDecimal 0.1` has the one
> digit 1, where the real nearest to a tenth has 55.

**Example** `#digits (toDecimal 0.1) = [1]`

**Law** `== (valOf (fromDecimal (toDecimal x)), x) andalso signBit (valOf (fromDecimal (toDecimal x))) = signBit x` for `isNormal x orelse class x = IEEEReal.SUBNORMAL` (for every `x : real`)

<details><summary>Other implementations (4)</summary>

- **Poly/ML 5.9.2** &mdash; toDecimal gives exp = 1, not 0, for zeros, infinities and NaNs
- **MLKit** &mdash; toDecimal gives sign = false for every NaN ("In all cases, the sign and class field capture the sign and class of r")
- **MLKit** &mdash; toDecimal produces and checks its digits in the current rounding mode, where the specification asks for TO\_NEAREST: under TO\_POSINF the digits of 0.1 are 10000000000000001, not 1
- **Poly/ML 5.9.2** &mdash; toDecimal of a zero has exp 1, not 0

</details>

<details><summary>Tests (32)</summary>

For `Real`, in [tests/basis/real\_fmt.sml](../../../../tests/basis/real_fmt.sml): `half` &middot; `one` &middot; `tenth` &middot; `three-tenths` &middot; `negative` &middot; `six-digits` &middot; `negative-exponent` &middot; `power-of-ten` &middot; `no-trailing-zeros` &middot; `third` &middot; `seventeen-digits` &middot; `maxFinite` &middot; `minNormalPos` &middot; `power-of-two` &middot; `minPos` &middot; `subnormal-class` &middot; `zero` &middot; `negzero` &middot; `posInf` &middot; `negInf` &middot; `law-digits-are-minimal-form` &middot; `nan` &middot; `negative-nan` &middot; `TO_POSINF-shortest` &middot; `TO_NEGINF-shortest` &middot; `TO_ZERO-round-trip`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `tenth` &middot; `maxFinite` &middot; `power-of-two` &middot; `minPos` &middot; `negative-zero` &middot; `TO_POSINF-shortest`

</details>

### <a name="val-fromdecimal"></a>`fromDecimal`

```sml
val fromDecimal : IEEEReal.decimal_approx -> real option
```

`fromDecimal d` is the real nearest to the decimal number `d`, or `NONE` when a digit of `d` is outside 0 to 9.

The conversion rounds to nearest, whatever rounding mode is in force.
The class `ZERO` or `INF` gives a zero or an infinity and `NAN` a NaN,
each with the sign of `d`. For `NORMAL` and `SUBNORMAL` the value is
that of the digits, the exponent and the sign, whatever class it turns
out to have: no digits, or only zeros, give a zero, and a value too
large gives an infinity and one too small a zero.

**Example** `Option.map toString (fromDecimal {class = IEEEReal.NORMAL, sign = true, digits = [1, 5], exp = 1}) = SOME "~1.5"`

**Example** `isSome (fromDecimal {class = IEEEReal.NORMAL, sign = false, digits = [10], exp = 0}) = false`

<details><summary>Other implementations (3)</summary>

- **MLKit** &mdash; fromDecimal of class NAN gives a NaN of the opposite sign: it negates posInf - posInf, whose sign bit the processor sets
- **MLKit** &mdash; fromDecimal converts the magnitude in the current rounding mode and negates it, where the specification asks for TO\_NEAREST: under TO\_NEGINF {sign = true, digits = \[1\], exp = 0} is \~0.09999999999999999, not \~0.1
- **MLton** &mdash; fromDecimal raises Overflow for the smallest int as the exponent

</details>

<details><summary>Tests (51)</summary>

For `Real`, in [tests/basis/real\_fmt.sml](../../../../tests/basis/real_fmt.sml): `half` &middot; `quarter` &middot; `positive-exponent` &middot; `large-exponent` &middot; `negative-exponent` &middot; `negative` &middot; `leading-zero-digits` &middot; `trailing-zero-digits` &middot; `seventeen-digits` &middot; `maxFinite` &middot; `minPos` &middot; `zero` &middot; `negzero` &middot; `posInf` &middot; `negInf` &middot; `zero-class-decides` &middot; `inf-class-decides` &middot; `no-digits-is-zero` &middot; `no-digits-is-negzero` &middot; `zero-digits-is-zero` &middot; `zero-digits-is-negzero` &middot; `subnormal-class-ignored` &middot; `normal-class-ignored` &middot; `too-large` &middot; `too-large-negative` &middot; `least-exponent` &middot; `least-exponent-of-zero` &middot; `most-exponent` &middot; `too-small` &middot; `too-small-negative` &middot; `digit-ten` &middot; `digit-negative` &middot; `digit-large` &middot; `law-inverts-toDecimal` &middot; `law-inverts-toDecimal-subnormal` &middot; `nan` &middot; `nan-class-decides` &middot; `negative-nan` &middot; `positive-nan` &middot; `TO_NEGINF-negative` &middot; `TO_NEGINF-positive` &middot; `TO_ZERO-positive` &middot; `TO_POSINF-negative` &middot; `keeps-the-rounding-mode`

For `Real32`, in [tests/basis/real32.sml](../../../../tests/basis/real32.sml): `least-exponent` &middot; `tenth` &middot; `negative` &middot; `NONE-bad-digit` &middot; `TO_NEGINF-negative` &middot; `TO_NEGINF-positive` &middot; `TO_ZERO-negative`

</details>

## See also

[`MATH`](../sig/MATH.md), [`IEEE_REAL`](../sig/IEEE_REAL.md), [`INTEGER`](../sig/INTEGER.md), [`STRING_CVT`](../sig/STRING_CVT.md), [`PACK_REAL`](../sig/PACK_REAL.md)

---

<sub>Generated by runedoc from lib/basis/sig\_real.sml; do not edit.</sub>
