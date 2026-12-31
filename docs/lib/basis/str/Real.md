# structure Real

[The Standard ML Basis Library](../README.md) &rsaquo; Numbers &rsaquo; [Structures](../structures.md) &rsaquo; **Real**

|  |  |
| --- | --- |
| Signature | [`REAL`](../sig/REAL.md) |
| Status | required |
| Members | 64 |
| Tests | 924 checks |
| Source | [lib/basis/real.sml](../../../../lib/basis/real.sml) |

## Synopsis

```sml
structure Real : REAL where type real = real
```

Real: floating-point numbers of IEEE 754 double precision, the type of
the top-level [`real`](../sig/REAL.md#type-real) and of its literals.

[`LargeReal`](Real.md) and [`Real64`](Real.md) are this structure by other names, and
[`Real.Math`](../str/Real.Math.md) its elementary functions, which the top level has as [`Math`](../sig/REAL.md#str-math).

## Members

What each means is on [`REAL`](../sig/REAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`real`](../sig/REAL.md#type-real) | `real` |
| val | [`!=`](../sig/REAL.md#val-op-bang-eq) | `real * real -> bool` |
| val | [`*`](../sig/REAL.md#val-op-star) | `real * real -> real` |
| val | [`*+`](../sig/REAL.md#val-op-star-plus) | `real * real * real -> real` |
| val | [`*-`](../sig/REAL.md#val-op-star-minus) | `real * real * real -> real` |
| val | [`+`](../sig/REAL.md#val-op-plus) | `real * real -> real` |
| val | [`-`](../sig/REAL.md#val-op-minus) | `real * real -> real` |
| val | [`/`](../sig/REAL.md#val-op-slash) | `real * real -> real` |
| val | [`<`](../sig/REAL.md#val-op-lt) | `real * real -> bool` |
| val | [`<=`](../sig/REAL.md#val-op-lt-eq) | `real * real -> bool` |
| val | [`==`](../sig/REAL.md#val-op-eq-eq) | `real * real -> bool` |
| val | [`>`](../sig/REAL.md#val-op-gt) | `real * real -> bool` |
| val | [`>=`](../sig/REAL.md#val-op-gt-eq) | `real * real -> bool` |
| val | [`?=`](../sig/REAL.md#val-op-question-eq) | `real * real -> bool` |
| val | [`abs`](../sig/REAL.md#val-abs) | `real -> real` |
| val | [`ceil`](../sig/REAL.md#val-ceil) | `real -> int` |
| val | [`checkFloat`](../sig/REAL.md#val-checkfloat) | `real -> real` |
| val | [`class`](../sig/REAL.md#val-class) | `real -> IEEEReal.float_class` |
| val | [`compare`](../sig/REAL.md#val-compare) | `real * real -> order` |
| val | [`compareReal`](../sig/REAL.md#val-comparereal) | `real * real -> IEEEReal.real_order` |
| val | [`copySign`](../sig/REAL.md#val-copysign) | `real * real -> real` |
| val | [`floor`](../sig/REAL.md#val-floor) | `real -> int` |
| val | [`fmt`](../sig/REAL.md#val-fmt) | `RuneWideStringCvt.realfmt -> real -> string` |
| val | [`fromDecimal`](../sig/REAL.md#val-fromdecimal) | `{class : IEEEReal.float_class, digits : int list, exp : int, sign : bool} -> real option` |
| val | [`fromInt`](../sig/REAL.md#val-fromint) | `int -> real` |
| val | [`fromLarge`](../sig/REAL.md#val-fromlarge) | `IEEEReal.rounding_mode -> real -> real` |
| val | [`fromLargeInt`](../sig/REAL.md#val-fromlargeint) | `IntInf.int -> real` |
| val | [`fromManExp`](../sig/REAL.md#val-frommanexp) | `{exp : int, man : real} -> real` |
| val | [`fromString`](../sig/REAL.md#val-fromstring) | `string -> real option` |
| val | [`isFinite`](../sig/REAL.md#val-isfinite) | `real -> bool` |
| val | [`isNan`](../sig/REAL.md#val-isnan) | `real -> bool` |
| val | [`isNormal`](../sig/REAL.md#val-isnormal) | `real -> bool` |
| val | [`max`](../sig/REAL.md#val-max) | `real * real -> real` |
| val | [`maxFinite`](../sig/REAL.md#val-maxfinite) | `real` |
| val | [`min`](../sig/REAL.md#val-min) | `real * real -> real` |
| val | [`minNormalPos`](../sig/REAL.md#val-minnormalpos) | `real` |
| val | [`minPos`](../sig/REAL.md#val-minpos) | `real` |
| val | [`negInf`](../sig/REAL.md#val-neginf) | `real` |
| val | [`nextAfter`](../sig/REAL.md#val-nextafter) | `real * real -> real` |
| val | [`posInf`](../sig/REAL.md#val-posinf) | `real` |
| val | [`precision`](../sig/REAL.md#val-precision) | `int` |
| val | [`radix`](../sig/REAL.md#val-radix) | `int` |
| val | [`realCeil`](../sig/REAL.md#val-realceil) | `real -> real` |
| val | [`realFloor`](../sig/REAL.md#val-realfloor) | `real -> real` |
| val | [`realMod`](../sig/REAL.md#val-realmod) | `real -> real` |
| val | [`realRound`](../sig/REAL.md#val-realround) | `real -> real` |
| val | [`realTrunc`](../sig/REAL.md#val-realtrunc) | `real -> real` |
| val | [`rem`](../sig/REAL.md#val-rem) | `real * real -> real` |
| val | [`round`](../sig/REAL.md#val-round) | `real -> int` |
| val | [`sameSign`](../sig/REAL.md#val-samesign) | `real * real -> bool` |
| val | [`scan`](../sig/REAL.md#val-scan) | `('a -> (char * 'a) option) -> 'a -> (real * 'a) option` |
| val | [`sign`](../sig/REAL.md#val-sign) | `real -> int` |
| val | [`signBit`](../sig/REAL.md#val-signbit) | `real -> bool` |
| val | [`split`](../sig/REAL.md#val-split) | `real -> {frac : real, whole : real}` |
| val | [`toDecimal`](../sig/REAL.md#val-todecimal) | `real -> {class : IEEEReal.float_class, digits : int list, exp : int, sign : bool}` |
| val | [`toInt`](../sig/REAL.md#val-toint) | `IEEEReal.rounding_mode -> real -> int` |
| val | [`toLarge`](../sig/REAL.md#val-tolarge) | `real -> real` |
| val | [`toLargeInt`](../sig/REAL.md#val-tolargeint) | `IEEEReal.rounding_mode -> real -> IntInf.int` |
| val | [`toManExp`](../sig/REAL.md#val-tomanexp) | `real -> {exp : int, man : real}` |
| val | [`toString`](../sig/REAL.md#val-tostring) | `real -> string` |
| val | [`trunc`](../sig/REAL.md#val-trunc) | `real -> int` |
| val | [`unordered`](../sig/REAL.md#val-unordered) | `real * real -> bool` |
| val | [`~`](../sig/REAL.md#val-op-tilde) | `real -> real` |
| structure | [`Math`](../str/Real.Math.md) | [`MATH`](../sig/MATH.md) |

## Notes

### 

> **Implementation** `Real.real/binary64`. [`Real.real`](../sig/REAL.md#type-real) is the top-level [`real`](../sig/REAL.md#type-real),
> the 64-bit IEEE double ([`radix`](../sig/REAL.md#val-radix) 2, [`precision`](../sig/REAL.md#val-precision) 53\), and so are [`LargeReal`](Real.md)
> and [`Real64`](Real.md); the optional [`Real32`](../str/Real32.md) is binary32. The conversions to and
> from text are correctly rounded, through the C library.

### \*+

> **Implementation** `Real.*+/fused`. Whether the multiplication and the
> addition are rounded once or twice is left to the implementation.

### floor

> **Implementation** `Real.floor/at-the-ends-of-int`. An `int` has 63 bits and
> a real 53, so near the ends of `int` not every integer is a real. `fromInt maxInt` is 2^62, which is one more than `maxInt`, and [`floor`](../sig/REAL.md#val-floor) of it raises
> [`Overflow`](../sig/GENERAL.md#exn-overflow); the largest real that [`floor`](../sig/REAL.md#val-floor), [`ceil`](../sig/REAL.md#val-ceil), [`trunc`](../sig/REAL.md#val-trunc) and [`round`](../sig/REAL.md#val-round)
> take is 2^62 - 512. `minInt` is a real, and `minInt - 0.5` is `minInt`
> itself, so all four give `minInt` for it.

### fmt

> **Reading** `Real.fmt/SCI-negzero`. A negative zero is written with its
> sign, because the formats are described as `[~]?` and [`signBit`](../sig/REAL.md#val-signbit) is set;
> MLton leaves the sign out.

> **Reading** `Real.fmt/GEN-integral-one`. In `GEN`, a number with no
> fractional part is written without a point, as C's `gcvt` does, and the
> shorter of the scientific and the fixed form is taken, a tie going to
> the fixed one: `fmt (GEN NONE) 1.0` is `"1"` and `fmt (GEN NONE) 1000.0`
> is `"1E3"`.

> **Reading** `Real.fmt/in-the-rounding-mode`. The page does not say how the
> digits are rounded: they are in the rounding mode in force, as those of
> the number with its sign, so that `FIX (SOME 1)` of `~1.25` in
> [`IEEEReal.TO_POSINF`](../sig/IEEE_REAL.md#con-to_posinf) is `"~1.2"`. `EXACT` is [`toDecimal`](../sig/REAL.md#val-todecimal)'s.

### fromLargeInt

> **Reading** `Real.fromLargeInt/tie-rounds-to-even-down`. The current
> rounding mode is used; under the default one a value exactly between two
> reals goes to the one whose last digit is even, and the digits that are
> dropped decide the rest.

### fromString

> **Reading** `Real.fromString/TO_NEGINF-negative`. The numeral is rounded in
> the rounding mode that is in force, as in MLton and in C's `strtod`;
> SML/NJ and Poly/ML always round to nearest. [`Real32.fromString`](../sig/REAL.md#val-fromstring) rounds
> once, straight to binary32, and not first to binary64.

### nextAfter

> **Reading** `Real.nextAfter/equal-zeros-returns-r`. "If `r = t` then it
> returns `r`": the two zeros are equal, so `nextAfter (~0.0, 0.0)` is
> `~0.0`. C's `nextafter` returns `t` there, and MLton and Poly/ML follow
> C.

### precision

> **Implementation** `Real.precision/double`. 53 for binary64, which is 52
> stored bits and the leading one that is not stored. The arithmetic must
> show that precision and no more: `1.0 + 2^~52` is greater than `1.0`,
> and `1.0 + 2^~53` rounds back to `1.0`.

### realFloor

> **Reading** `Real.realFloor/negzero-sign`. The specification is silent
> about the sign of a zero result; IEEE 754 keeps the sign of the operand,
> so `realFloor ~0.5` is `~0.0`. The same holds for [`realCeil`](../sig/REAL.md#val-realceil),
> [`realTrunc`](../sig/REAL.md#val-realtrunc) and [`realRound`](../sig/REAL.md#val-realround).

### realRound

> **Reading** `Real.realRound/tie-half`. A value exactly between two whole
> numbers goes to the even one, as it does for [`round`](../sig/REAL.md#val-round): the specification
> states the rule under [`round`](../sig/REAL.md#val-round) alone, and IEEE 754's rounding to an
> integral value agrees.

### rem

> **Reading** `Real.rem/exact-multiple-negative-x`. The sign of a zero
> remainder is left open: the specification asks for the sign of `x`, and
> the definition `x - n * y` gives a positive zero.

### scan

> **Reading** `Real.scan/what-is-left-in-the-stream`. A point needs a digit
> after it, and so does the `E` of an exponent with its sign: what does not
> complete is left in the stream. `"1."` gives 1.0 and leaves the point,
> `"1E~"` gives 1.0 and leaves `E~`, and `"."`, `"~."` and `".E1"` give
> `NONE`. Of the words the longest is tried first, so that `"infinit"` gives
> infinity and leaves `init`.

### signBit

> **Reading** `Real.signBit/zeros`. It looks at the bit and not at the value,
> so it tells the two zeros apart and answers for a NaN as well.

### toDecimal

> **Reading** `Real.toDecimal/shortest-digits`. The digits are the fewest
> that [`fromDecimal`](../sig/REAL.md#val-fromdecimal) reads back as the same real, not the exact expansion,
> which every real has and which is long: `toDecimal 0.1` has the one
> digit 1, where the real nearest to a tenth has 55.

### toManExp

> **Reading** `Real.toManExp/one`. The specification writes the range of the
> significand as "1.0 \<= man \* radix \< radix", which for radix 2 means
> `0.5 <= |man| < 1.0`: the convention of C's `frexp`, and not the one
> that puts the point after the first digit. For a zero, an infinity or a
> NaN the significand is `x` itself; the exponent of a zero is 0, and that
> of an infinity or a NaN is left open.

<details><summary>Other implementations (73)</summary>

- **MLKit** &mdash; the optimiser compiles 0.0 + e and e + 0.0 as e, so 0.0 + \~0.0 is \~0.0, not 0.0 (with --no\_optimiser it is 0.0)
- **SML/NJ** &mdash; Real.ceil minPos is 0: ceil is \~1 - floor (\~(x + 1.0)), which is one too small whenever x + 1.0 rounds (docs/bugreport/smlnj/Real.ceil)
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; floor, ceil, trunc and round do not raise Overflow for a real above maxInt; the result wraps around
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil and trunc of minInt (and of minInt - 0.5) give maxInt: floor accepts reals up to 2^62 + 2048, and its tagging wraps them around (docs/bugreport/smlnj/Real.ceil)
- **SML/NJ 110.99.9 (64-bit), SML/NJ development 2026.2** &mdash; ceil of the largest real below 2^62, an integer, is one less than it: ceil is \~1 - floor (\~(x + 1.0)), and x + 1.0 rounds (docs/bugreport/smlnj/Real.ceil)
- **MLKit** &mdash; ceil of 2^62, the first real above maxInt, is minInt, not Overflow: the runtime compares with maxInt written as a double, which is 2^62
- **MLKit** &mdash; ceil of minInt = \~2^62 (and of minInt - 0.5, the same real) raises Overflow: the runtime compares with minInt - 1.0, which rounds to minInt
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
- **MLKit** &mdash; fromDecimal of class NAN gives a NaN of the opposite sign: it negates posInf - posInf, whose sign bit the processor sets
- **MLKit** &mdash; fromDecimal converts the magnitude in the current rounding mode and negates it, where the specification asks for TO\_NEAREST: under TO\_NEGINF {sign = true, digits = \[1\], exp = 0} is \~0.09999999999999999, not \~0.1
- **MLton** &mdash; fromDecimal raises Overflow for the smallest int as the exponent
- **SML/NJ (32-bit)** &mdash; Real.fromLargeInt (2^100 + 2^47 + 1) rounds down to 2^100: it adds the top three 30-bit digits in floating point, rounding twice, and drops the rest (docs/bugreport/smlnj/Real.fromLargeInt)
- **MLKit** &mdash; fromLargeInt adds up the reals of 30-bit parts, rounding at each step: 2^100 + 2^47 + 1 becomes 2^100, not 2^100 + 2^48
- **SML/NJ** &mdash; fromLargeInt rounds the magnitude in the current rounding mode and negates it: under TO\_NEGINF \~(2^53 + 1) is \~2^53, not \~(2^53 + 2) ("the current rounding mode is used to determine the resulting value") (docs/bugreport/smlnj/Real.fromLargeInt)
- **MLKit** &mdash; fromLargeInt rounds the magnitude in the current rounding mode and negates it: under TO\_NEGINF \~(2^53 + 1) is \~2^53, not \~(2^53 + 2) ("the current rounding mode is used to determine the resulting value")
- **SML/NJ** &mdash; fromManExp {man = 0.5, exp = \~1073} is 0.0, not minPos: every result below 2^-1021 is 0.0 (docs/bugreport/smlnj/Real.fromManExp; smlnj/legacy\#254, closed as fixed in 110.99.3)
- **Poly/ML 5.9.2** &mdash; fromManExp {man = minPos, exp = 2074} is inf, not 2^1000
- **SML/NJ** &mdash; scan skips only space, tab and newline, not the other Char.isSpace characters (\\r, \\v, \\f)
- **SML/NJ** &mdash; scan is not correctly rounded (long digit strings, minNormalPos, 2^53 + 1 + epsilon), and no format gives the 17 digits of a round trip
- **Poly/ML 5.9.2** &mdash; fromString of 2^53 + 1 + 10^-21 gives 2^53, not 2^53 + 2, as if the digits stopped at the tie 2^53 + 1
- **SML/NJ, Poly/ML 5.9.2** &mdash; another reading of the specification: fromString rounds to nearest in every rounding mode; the test takes MLton's reading (and C's), that a numeral is rounded in the current mode
- **SML/NJ (32-bit)** &mdash; fromString "1.5e\~2" is not the real nearest 0.015: it rounds with Word64 shifts, which the 32-bit build gets wrong for a shift by 0 (docs/bugreport/smlnj/Word64/shifts-and-negation; smlnj/legacy\#373); under xc1 through the shim's real\_from\_string, which is the host's Real.fromString
- **MLton, Poly/ML, MLKit** &mdash; another reading of the specification: nextAfter (r, t) with r = t returns t, as C's nextafter does; the test takes the reading of SML/NJ, r ("If r = t then it returns r", and 0.0 = \~0.0)
- **Poly/ML** &mdash; Real.nextAfter (posInf, 0.0) is maxFinite, not posInf
- **SML/NJ** &mdash; realFloor, realCeil and realTrunc are inexact beyond 2^52 (realFloor 1E300 \<\> 1E300, realCeil maxFinite = inf)
- **SML/NJ** &mdash; realCeil, realTrunc and realRound lose the sign of a zero result
- **SML/NJ** &mdash; Real.realFloor 0.0 is \~0.0
- **Poly/ML** &mdash; realRound of 0.49999999999999994 is 1 (it adds 0.5 and floors; round gives 0)
- **Poly/ML** &mdash; Real.realRound (2^52 + 1) is 2^52 + 2, and realRound \~(2^52 + 1) is \~2^52
- **Poly/ML** &mdash; realRound depends on the rounding mode: it is floor (x + 0.5), or ceil (x - 0.5) for an even number and a half, and the sum is rounded in the mode that is set (libpolyml/reals.cpp, PolyRealRound), so that 0.49999999999999994 gives 1, 2^52 + 1 gives 2^52 + 2, a zero result loses its sign, and under TO\_NEGINF realRound 0.5 is \~0.0
- **Poly/ML** &mdash; realRound depends on the rounding mode: it adds 0.5 and the sum is rounded in the mode that is set (libpolyml/reals.cpp, PolyRealRound)
- **Poly/ML** &mdash; Real.realRound (\~0.25) is 0.0, not \~0.0
- **SML/NJ** &mdash; realRound is x + 2^52 - 2^52 (x - 2^52 + 2^52 below zero) to nearest, and the sum is rounded: Real.realRound (2^52 + 1) is 2^52, realRound \~(2^52 + 1) is \~2^52
- **SML/NJ** &mdash; realRound loses the sign of a zero result whatever the rounding mode: realRound \~0.5 is 0.0
- **SML/NJ** &mdash; realRound loses the sign of a zero result whatever the rounding mode: realRound \~0.49999999999999994 is 0.0
- **MLKit** &mdash; realRound depends on the rounding mode, as (x + 2^52) - 2^52 would: under TO\_POSINF realRound 2.5 is 3.0, under TO\_NEGINF realRound 1.5 is 1.0 and realRound 0.5 is \~0.0
- **MLKit** &mdash; realRound depends on the rounding mode: under TO\_POSINF realRound 2.5 is 3.0
- **MLton** &mdash; Real.rem (0.0, 0.0) is 0.0, not NaN
- **MLton** &mdash; Real.rem computes x - n\*y in floating point: rem (1.5E12, 3.1E\~10) = 2.44140625E\~4, larger than y
- **SML/NJ** &mdash; Real.rem (x, inf) is NaN, not x
- **SML/NJ** &mdash; Real.rem is inexact: rem (210.25, 176.25) = 34.000000000000007
- **SML/NJ** &mdash; rem (±inf, y) is a zero, not NaN
- **SML/NJ** &mdash; rem (x, ±0.0) is a zero, not NaN
- **SML/NJ (64-bit), SML/NJ development** &mdash; round is floor (x + 0.5), or ceil (x - 0.5) where that is odd, and the sums are rounded in the rounding mode that is set (smlnj/init/pervasive.sml): round (2^52 + 1) is 2^52 + 2 to nearest and 2^52 under TO\_NEGINF
- **SML/NJ (64-bit), SML/NJ development** &mdash; under TO\_POSINF round 2^53 is 2^53 + 2: round is floor (x + 0.5), and x + 0.5 rounds up
- **SML/NJ** &mdash; round (0.5 + 2^\~53) is 0, not 1: floor (x + 0.5) is 1, since x + 0.5 rounds to 1 (but under TO\_POSINF), and being odd gives way to ceil (x - 0.5), which is 0, ceil being \~1 - floor (\~(x - 0.5 + 1.0)) and the sum rounding to 1 (docs/bugreport/smlnj/Real.ceil)
- **SML/NJ (32-bit)** &mdash; Real.round (minInt - 0.5) raises Overflow although the tie rounds to the even minInt: round computes ceil (x - 0.5), which is out of range (docs/bugreport/smlnj/Real.ceil)
- **MLKit** &mdash; round is floor (x + 0.5), or floor x where x + 0.5 is whole and floor x even, and x + 0.5 is rounded in the rounding mode that is set (lib/mlkit/basis/Real.sml): round (2^52 + 1) is 2^52 + 2 and round \~(2^52 + 1) is \~2^52 to nearest
- **MLKit** &mdash; round (0.5 + 2^\~53) is 0, not 1: x + 0.5 rounds to 1 (but under TO\_POSINF), which round takes for a tie, and floor x is 0, which is even
- **MLKit** &mdash; under TO\_POSINF round (2^62 - 512) is minInt: x + 0.5 rounds up to 2^62, whose floor wraps around (as ceil's does: Real.ceil/Overflow-above-maxInt)
- **SML/NJ** &mdash; scan consumes a decimal point that no digit follows ("1." leaves "", "1.E5" is 1E5)
- **Poly/ML 5.9.2** &mdash; toDecimal gives exp = 1, not 0, for zeros, infinities and NaNs
- **MLKit** &mdash; toDecimal gives sign = false for every NaN ("In all cases, the sign and class field capture the sign and class of r")
- **MLKit** &mdash; toDecimal produces and checks its digits in the current rounding mode, where the specification asks for TO\_NEAREST: under TO\_POSINF the digits of 0.1 are 10000000000000001, not 1
- **MLKit** &mdash; toInt TO\_POSINF is ceil, which gives minInt for 2^62 instead of raising Overflow
- **MLKit** &mdash; toInt TO\_POSINF and TO\_ZERO are ceil and trunc, which raise Overflow for minInt = \~2^62
- **MLKit** &mdash; toLargeInt rounds the magnitude of a negative real in the mode given, so that TO\_NEGINF and TO\_POSINF are exchanged for it: toLargeInt TO\_NEGINF \~2.5 is \~2
- **MLKit** &mdash; toLargeInt rounds the magnitude of a negative real in the mode given, so that TO\_NEGINF and TO\_POSINF disagree with floor and ceil on negative reals
- **Poly/ML** &mdash; toString prints integral values with ".0" ("1.0")
- **Poly/ML** &mdash; toString does not choose the shorter of the two notations ("10000000000.0", "0.000125")
- **MLKit** &mdash; toString is C's %.12g with ".0" added to an integral result ("1.0")
- **MLKit** &mdash; toString is C's %.12g: it chooses the notation by the exponent, not the shorter one ("10000000000.0", "0.000125")
- **MLKit** &mdash; trunc of minInt = \~2^62 (and of minInt - 0.5, the same real) raises Overflow: the runtime compares with minInt - 1.0, which rounds to minInt

</details>

---

<sub>Generated by runedoc from lib/basis/real.sml; do not edit.</sub>
