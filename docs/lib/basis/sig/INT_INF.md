# signature INT_INF

[The Standard ML Basis Library](../README.md) &rsaquo; Numbers &rsaquo; **INT_INF**

|  |  |
| --- | --- |
| Status | optional |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | 164 checks of 10 entries |
| Source | [lib/basis/sig\_int\_inf.sml](../../../../lib/basis/sig_int_inf.sml) |

## Synopsis

```sml
signature INT_INF
structure IntInf :> INT_INF  (* optional *)
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IntInf`](../str/IntInf.md) | IntInf: an immediate where the number fits the word, else a sign and an immutable packed magnitude (haskell98 M31, D20 D). The VM's primitives add, subtract, multiply, divide and compare, two immediates in line and the rest in the runtime (runtime/intinf.c); this structure does the rest over the parts of a number, its sign and its magnitude, whose bytes are little endian, independent of the workspace's limb width. Arrays below are private scratch and never escape in a value. | [lib/basis/intinf.sml](../../../../lib/basis/intinf.sml) |

Integers of arbitrary precision: everything [`INTEGER`](../sig/INTEGER.md) has, and the
operations that make sense only, or mostly, without a bound.

[`IntInf.int`](../sig/INTEGER.md#type-int) has no smallest and no largest value: [`precision`](../sig/INTEGER.md#val-precision), [`minInt`](../sig/INTEGER.md#val-minint)
and [`maxInt`](../sig/INTEGER.md#val-maxint) are `NONE`, and no operation raises [`Overflow`](../sig/GENERAL.md#exn-overflow) except the
conversions to a bounded type. The bit operations treat an integer as an
infinite string of bits in two's complement, so that a negative number has
infinitely many leading ones and `notb i` is `~(i + 1)`.

> **Implementation** `IntInf.int/limbs`. A type of the VM's: a number that
> fits 63 bits is an immediate, the same word as an [`int`](../sig/INTEGER.md#type-int) of it, and a
> larger one a sign and immutable little-endian magnitude bytes.
> Normalization gives equal numbers equal values, so `=` compares them.
> [`LargeInt`](../str/IntInf.md) is [`IntInf`](../str/IntInf.md). Addition, subtraction, multiplication, the four
> divisions, negation, the comparisons and the conversions from and to
> [`int`](../sig/INTEGER.md#type-int) are primitives of the VM, which do two immediates in line, as an
> [`int`](../sig/INTEGER.md#type-int)'s are done, and the rest in the runtime: with GMP's multiplication
> and division where the register VM selects GMP and an operand is large,
> and otherwise with its own 32-bit digits, in memory of its own freed
> before the primitive returns. The bit operations, the shifts, [`pow`](#val-pow) and
> the conversions to text and from it are SML over a number's sign and
> magnitude, with indexed 30-bit scratch digits (15-bit on narrow hosts)
> that storage primitives pack and unpack, or GMP's where it is selected.
> Every path enforces a finite operational magnitude budget (134217728 bits
> by default, `runevm --intinf-max-bits`): an operation that would make a
> number past it raises [`Size`](../sig/GENERAL.md#exn-size) before it makes anything, not [`Overflow`](../sig/GENERAL.md#exn-overflow),
> since there is no precision. The budget is configurable and does not
> change `precision = NONE`. Normalization checks the machine boundary without
> raising an exception. The SML paths reuse private scratch digits for bit
> operations and right shifts, returning small results without packing
> them first. Positive OR/XOR with a small operand visits only low bytes.
> Public values remain immutable.

Decimal formatting uses GMP's conversion when that backend is selected.
The independent SML formatter overwrites one private quotient workspace
while extracting decimal chunks, avoiding quadratic temporary allocation.
SML supplies the sign in both cases; zero prints as `0` and a negative
value starts with [`~`](../sig/INTEGER.md#val-op-tilde). Formatting a large value obeys the magnitude budget.

> **Implementation** `INT_INF/constants`. An integer constant may have the type
> [`IntInf.int`](../sig/INTEGER.md#type-int), and then be of any size, and the overloaded operators work
> at it. The specification promises neither, so the suite builds its numbers
> with [`fromInt`](../sig/INTEGER.md#val-fromint), [`fromString`](../sig/INTEGER.md#val-fromstring) and arithmetic.

## Contents

[Division](#division) &middot;
[Powers and logarithms](#powers-and-logarithms) &middot;
[Bits](#bits)

## Interface

<pre>
signature INT_INF =
sig
  include INTEGER
  val <a href="#val-divmod">divMod</a> : int * int -&gt; int * int
  val <a href="#val-quotrem">quotRem</a> : int * int -&gt; int * int
  val <a href="#val-pow">pow</a> : int * Int.int -&gt; int
  val <a href="#val-log2">log2</a> : int -&gt; Int.int
  val <a href="#val-orb">orb</a> : int * int -&gt; int
  val <a href="#val-xorb">xorb</a> : int * int -&gt; int
  val <a href="#val-andb">andb</a> : int * int -&gt; int
  val <a href="#val-notb">notb</a> : int -&gt; int
  val <a href="#val-op-lt-lt">&lt;&lt;</a> : int * Word.word -&gt; int
  val <a href="#val-op-tilde-gt-gt">~&gt;&gt;</a> : int * Word.word -&gt; int
end
</pre>

**Included from [`INTEGER`](../sig/INTEGER.md)**: `include INTEGER`

| Member |  |  |
| --- | --- | --- |
| [`int`](../sig/INTEGER.md#type-int) | eqtype | The type of integers of this structure. |
| [`toLarge`](../sig/INTEGER.md#val-tolarge) | val | `toLarge i` is `i` as an integer of `LargeInt`, which loses nothing. |
| [`fromLarge`](../sig/INTEGER.md#val-fromlarge) | val | `fromLarge i` is the integer of this structure with the value `i`. |
| [`toInt`](../sig/INTEGER.md#val-toint) | val | `toInt i` is `i` as an integer of the default structure `Int`. |
| [`fromInt`](../sig/INTEGER.md#val-fromint) | val | `fromInt i` is the integer of this structure with the value `i`. |
| [`precision`](../sig/INTEGER.md#val-precision) | val | `precision` is the number of bits of an integer of this structure, sign included, or `NONE` when there is no bound. |
| [`minInt`](../sig/INTEGER.md#val-minint) | val | `minInt` is the smallest integer of this structure, or `NONE` when there is none. |
| [`maxInt`](../sig/INTEGER.md#val-maxint) | val | `maxInt` is the largest integer of this structure, or `NONE` when there is none. |
| [`+`](../sig/INTEGER.md#val-op-plus) | val | `i + j` is the sum. |
| [`-`](../sig/INTEGER.md#val-op-minus) | val | `i - j` is the difference. |
| [`*`](../sig/INTEGER.md#val-op-star) | val | `i * j` is the product. |
| [`div`](../sig/INTEGER.md#val-div) | val | `i div j` is the quotient, rounded towards negative infinity. |
| [`mod`](../sig/INTEGER.md#val-mod) | val | `i mod j` is what `div` leaves over: it has the sign of `j`. |
| [`quot`](../sig/INTEGER.md#val-quot) | val | `quot (i, j)` is the quotient, rounded towards zero. |
| [`rem`](../sig/INTEGER.md#val-rem) | val | `rem (i, j)` is what `quot` leaves over: it has the sign of `i`. |
| [`compare`](../sig/INTEGER.md#val-compare) | val | `compare (i, j)` orders two integers. |
| [`<`](../sig/INTEGER.md#val-op-lt) | val | `i < j`, `i <= j`, `i > j` and `i >= j` compare two integers. |
| [`<=`](../sig/INTEGER.md#val-op-lt-eq) | val |  |
| [`>`](../sig/INTEGER.md#val-op-gt) | val |  |
| [`>=`](../sig/INTEGER.md#val-op-gt-eq) | val |  |
| [`~`](../sig/INTEGER.md#val-op-tilde) | val | `~i` is the negation of `i`. |
| [`abs`](../sig/INTEGER.md#val-abs) | val | `abs i` is the magnitude of `i`. |
| [`min`](../sig/INTEGER.md#val-min) | val | `min (i, j)` is the smaller of the two. |
| [`max`](../sig/INTEGER.md#val-max) | val | `max (i, j)` is the larger of the two. |
| [`sign`](../sig/INTEGER.md#val-sign) | val | `sign i` is \~1, 0 or 1, as `i` is negative, zero or positive. |
| [`sameSign`](../sig/INTEGER.md#val-samesign) | val | `sameSign (i, j)` is `true` when `i` and `j` have the same sign. |
| [`fmt`](../sig/INTEGER.md#val-fmt) | val | `fmt radix i` is the text of `i` in the given base, with `~` for a negative number. |
| [`toString`](../sig/INTEGER.md#val-tostring) | val | `toString i` is the text of `i` in base 10. |
| [`scan`](../sig/INTEGER.md#val-scan) | val | `scan radix getc strm` reads an integer in the given base from `strm`. |
| [`fromString`](../sig/INTEGER.md#val-fromstring) | val | `fromString s` is the integer that the text `s` begins with in base 10, or `NONE`. |

## Division

### <a name="val-divmod"></a>`divMod`

```sml
val divMod : int * int -> int * int
```

`divMod (i, j)` is the pair `(i div j, i mod j)`, computed in one
division.

The quotient is rounded towards negative infinity and the remainder has
the sign of `j`.

**Raises** [`Div`](../sig/GENERAL.md#exn-div) if `j` is zero.

**Law** `divMod (i, j) = (i div j, i mod j)` (for every `i : IntInf.int`, `j : IntInf.int`)

**Example** `divMod (~7, 2) = (~4, 1)`

<details><summary>Tests (12)</summary>

For `IntInf`, in [tests/basis/intinf.sml](../../../../tests/basis/intinf.sml): `*` &middot; `Div` (raises Div) &middot; `Div-zero-by-zero` (raises Div) &middot; `Div-2^100` (raises Div) &middot; `10^30+7-by-10^15` &middot; `~10^30-7-by-10^15` &middot; `2^200+1-by-~2^200` &middot; `small-by-2^200` &middot; `as-Int*` &middot; `law*` &middot; `remainder*` &middot; `div-and-mod*`

</details>

### <a name="val-quotrem"></a>`quotRem`

```sml
val quotRem : int * int -> int * int
```

`quotRem (i, j)` is the pair `(quot (i, j), rem (i, j))`, computed in one
division.

The quotient is rounded towards zero and the remainder has the sign of
`i`.

**Raises** [`Div`](../sig/GENERAL.md#exn-div) if `j` is zero.

**Law** `quotRem (i, j) = (quot (i, j), rem (i, j))` (for every `i : IntInf.int`, `j : IntInf.int`)

**Example** `quotRem (~7, 2) = (~3, ~1)`

<details><summary>Tests (12)</summary>

For `IntInf`, in [tests/basis/intinf.sml](../../../../tests/basis/intinf.sml): `*` &middot; `Div` (raises Div) &middot; `Div-zero-by-zero` (raises Div) &middot; `Div-~2^100` (raises Div) &middot; `10^30+7-by-10^15` &middot; `~10^30-7-by-10^15` &middot; `2^200+1-by-~2^200` &middot; `small-by-2^200` &middot; `as-Int*` &middot; `law*` &middot; `remainder*` &middot; `quot-and-rem*`

</details>

## Powers and logarithms

### <a name="val-pow"></a>`pow`

```sml
val pow : int * Int.int -> int
```

`pow (i, j)` is `i` to the power `j`.

For a negative `j` the result is what is left of `1 / i^~j` as an integer:
1 when `i` is 1; for `i` of \~1, \~1 when `j` is odd and 1 when it is even;
and 0 for every other `i` but 0.

**Raises** [`Div`](../sig/GENERAL.md#exn-div) if `i` is zero and `j` is negative.

**Law** `pow (i, Int.+ (j, k)) = pow (i, j) * pow (i, k)` for `Int.>= (j, 0) andalso Int.>= (k, 0)`, and it is run for `j` from `Arb.intRange (0, 15)`
and `k` from `Arb.intRange (0, 15)`, as a larger power of a large number
takes long (for every `i : IntInf.int`, `j : int`, `k : int`)

**Example** `pow (2, 100) = 1267650600228229401496703205376`

**Example** `pow (~1, ~3) = ~1`

<details><summary>Other implementations (2)</summary>

- **SML/NJ** &mdash; IntInf.pow (i, j) is 0 for \| i \| = 1 and j \< 0
- **SML/NJ** &mdash; pow (1, j) and pow (\~1, j) for a negative j are 0, where the page has "\|i\| = 1: i^j"

</details>

<details><summary>Tests (22)</summary>

For `IntInf`, in [tests/basis/intinf.sml](../../../../tests/basis/intinf.sml): `*` &middot; `Div-zero-to-minus-one` (raises Div) &middot; `Div-zero-to-minus-five` (raises Div) &middot; `minus-one-to-minus-three` &middot; `minus-one-to-minus-two` &middot; `one-to-minus-five` &middot; `two-to-minus-one` &middot; `2-to-64` &middot; `2-to-100` &middot; `2-to-200` &middot; `~2-to-201` &middot; `~2-to-200` &middot; `10-to-30` &middot; `2^64-squared` &middot; `2^100-to-one` &middot; `2^100-to-zero` &middot; `2^100-to-minus-one` &middot; `~2^100-to-minus-two` &middot; `as-Int*` &middot; `cube*` &middot; `sum-of-exponents*` &middot; `of-product*`

</details>

### <a name="val-log2"></a>`log2`

```sml
val log2 : int -> Int.int
```

`log2 i` is the largest `k` for which `2^k <= i`: the position of the
highest bit of `i`.

**Raises** [`Domain`](../sig/GENERAL.md#exn-domain) if `i <= 0`.

**Law** `pow (2, log2 i) <= i andalso i < pow (2, Int.+ (log2 i, 1))` for `i > 0` (for every `i : IntInf.int`)

**Example** `log2 (pow (2, 100)) = 100`

<details><summary>Tests (11)</summary>

For `IntInf`, in [tests/basis/intinf.sml](../../../../tests/basis/intinf.sml): `*` &middot; `2^100` &middot; `2^100-1` &middot; `2^100+1` &middot; `2^1000` &middot; `10^30` &middot; `Domain-zero` (raises Domain) &middot; `Domain-minus-one` (raises Domain) &middot; `Domain-~2^100` (raises Domain) &middot; `number-of-digits*` &middot; `bounds*`

</details>

## Bits

### <a name="val-orb"></a>`orb`

```sml
val orb : int * int -> int
```

`orb (i, j)` is the bitwise "or" of `i` and `j`.

**Example** `orb (12, 3) = 15`

<details><summary>Tests (17)</summary>

For `IntInf`, in [tests/basis/intinf.sml](../../../../tests/basis/intinf.sml): `*` &middot; `2^200-or-2^100` &middot; `~2^200-or-2^100` &middot; `~2^200-or-2^200-1` &middot; `edge-2^62-1-with-2^62-1` &middot; `edge-2^62-with-2^62-1` &middot; `edge-~2^62-with-2^62-1` &middot; `edge-~2^62-1-with-2^62-1` &middot; `edge-2^63-1-with-2^62-1` &middot; `edge-~2^63-with-2^62-1` &middot; `edge-~2^63-1-with-2^62-1` &middot; `edge-2^31-1-with-2^62-1` &middot; `edge-~2^31-with-2^62-1` &middot; `edge-2^64-1-with-2^62-1` &middot; `model*` &middot; `de-morgan*` &middot; `andb-plus-orb*`

</details>

### <a name="val-xorb"></a>`xorb`

```sml
val xorb : int * int -> int
```

`xorb (i, j)` is the bitwise exclusive "or" of `i` and `j`.

**Law** `xorb (i, i) = 0` (for every `i : IntInf.int`)

**Example** `xorb (12, 10) = 6`

<details><summary>Other implementations (1)</summary>

- **SML/NJ (64-bit), SML/NJ development** &mdash; IntInf.xorb (2^62 - 1, \~1) is 0, not \~2^62, which notb (2^62 - 1) gives; 2^62 - 1 and \~2^62 are its Int.maxInt and Int.minInt

</details>

<details><summary>Tests (17)</summary>

For `IntInf`, in [tests/basis/intinf.sml](../../../../tests/basis/intinf.sml): `*` &middot; `2^200+2^100-xor-2^100` &middot; `~2^200-xor-2^200-1` &middot; `minus-one-xor-2^200` &middot; `edge-2^62-1-with-~1` &middot; `edge-2^62-with-~1` &middot; `edge-~2^62-with-~1` &middot; `edge-~2^62-1-with-~1` &middot; `edge-2^63-1-with-~1` &middot; `edge-~2^63-with-~1` &middot; `edge-~2^63-1-with-~1` &middot; `edge-2^31-1-with-~1` &middot; `edge-~2^31-with-~1` &middot; `edge-2^64-1-with-~1` &middot; `model*` &middot; `orb-minus-andb*` &middot; `self*`

</details>

### <a name="val-andb"></a>`andb`

```sml
val andb : int * int -> int
```

`andb (i, j)` is the bitwise "and" of `i` and `j`.

A negative number has ones without end to the left:

**Example** `andb (~1, 255) = 255`

<details><summary>Tests (17)</summary>

For `IntInf`, in [tests/basis/intinf.sml](../../../../tests/basis/intinf.sml): `*` &middot; `2^200-with-*` &middot; `2^200-1-and-2^100` &middot; `~2^100-and-2^200-1` &middot; `edge-2^62-1-with-~2^62` &middot; `edge-2^62-with-~2^62` &middot; `edge-~2^62-with-~2^62` &middot; `edge-~2^62-1-with-~2^62` &middot; `edge-2^63-1-with-~2^62` &middot; `edge-~2^63-with-~2^62` &middot; `edge-~2^63-1-with-~2^62` &middot; `edge-2^31-1-with-~2^62` &middot; `edge-~2^31-with-~2^62` &middot; `edge-2^64-1-with-~2^62` &middot; `model*` &middot; `de-morgan*` &middot; `commutative*`

</details>

### <a name="val-notb"></a>`notb`

```sml
val notb : int -> int
```

`notb i` is `i` with every bit inverted.

**Law** `notb i = ~(i + 1)` (for every `i : IntInf.int`)

**Example** `notb 0 = ~1`

<details><summary>Tests (16)</summary>

For `IntInf`, in [tests/basis/intinf.sml](../../../../tests/basis/intinf.sml): `*` &middot; `2^200` &middot; `~2^200` &middot; `edge-2^62-1-notb` &middot; `edge-2^62-notb` &middot; `edge-~2^62-notb` &middot; `edge-~2^62-1-notb` &middot; `edge-2^63-1-notb` &middot; `edge-~2^63-notb` &middot; `edge-~2^63-1-notb` &middot; `edge-2^31-1-notb` &middot; `edge-~2^31-notb` &middot; `edge-2^64-1-notb` &middot; `model*` &middot; `negation-minus-one*` &middot; `involution*`

</details>

### <a name="val-op-lt-lt"></a>`<<`

```sml
val << : int * Word.word -> int
```

`<< (i, n)` is `i` shifted left by `n` bits: `i * 2^n`.

**Law** `<< (i, n) = i * pow (2, Word.toInt n)`, run for `n` from
`Arb.wordRange (0w0, 0w4095)` (for every `i : IntInf.int`, `n : word`)

**Example** `<< (1, 0w100) = pow (2, 100)`

<details><summary>Tests (18)</summary>

For `IntInf`, in [tests/basis/intinf.sml](../../../../tests/basis/intinf.sml): `*` &middot; `one-by-100` &middot; `minus-one-by-100` &middot; `one-by-200` &middot; `2^36-by-64` &middot; `three-by-1000` &middot; `edge-2^62-1-by-1` &middot; `edge-2^62-by-1` &middot; `edge-~2^62-by-1` &middot; `edge-~2^62-1-by-1` &middot; `edge-2^63-1-by-1` &middot; `edge-~2^63-by-1` &middot; `edge-~2^63-1-by-1` &middot; `edge-2^31-1-by-1` &middot; `edge-~2^31-by-1` &middot; `edge-2^64-1-by-1` &middot; `model*` &middot; `times-power*`

</details>

### <a name="val-op-tilde-gt-gt"></a>`~>>`

```sml
val ~>> : int * Word.word -> int
```

`~>> (i, n)` is `i` shifted right by `n` bits with its sign kept: `i div 2^n`, rounded towards negative infinity.

**Law** `~>> (i, n) = i div pow (2, Word.toInt n)`, run for `n` from
`Arb.wordRange (0w0, 0w4095)`, as `Word.toInt n` overflows for a larger
shift (for every `i : IntInf.int`, `n : word`)

**Example** `~>> (~5, 0w1) = ~3`

<details><summary>Other implementations (1)</summary>

- **Poly/ML 5.9.2** &mdash; IntInf.\~\>\> of a negative number that does not fit a machine word rounds towards zero, not down (\~2^100 \~\>\> 0w101 is 0, not \~1); 5.7.1 rounds down

</details>

<details><summary>Tests (22)</summary>

For `IntInf`, in [tests/basis/intinf.sml](../../../../tests/basis/intinf.sml): `*` &middot; `2^100-by-100` &middot; `2^100-by-101` &middot; `~2^100-by-100` &middot; `~2^100-by-101` &middot; `~2^100-by-99` &middot; `~2^100-1-by-100` &middot; `2^200-by-100` &middot; `2^164-by-64` &middot; `edge-2^62-1-by-1` &middot; `edge-2^62-by-1` &middot; `edge-~2^62-by-1` &middot; `edge-~2^62-1-by-1` &middot; `edge-2^63-1-by-1` &middot; `edge-~2^63-by-1` &middot; `edge-~2^63-1-by-1` &middot; `edge-2^31-1-by-1` &middot; `edge-~2^31-by-1` &middot; `edge-2^64-1-by-1` &middot; `model*` &middot; `floor-by-power*` &middot; `after-shift-left*`

</details>

## See also

[`INTEGER`](../sig/INTEGER.md), [`WORD`](../sig/WORD.md)

---

<sub>Generated by runedoc from lib/basis/sig\_int\_inf.sml; do not edit.</sub>
