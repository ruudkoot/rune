# signature RATIONAL

[Rational numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **RATIONAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/rational/rational\_sig.sml](../../../../lib/rational/rational_sig.sml) |

## Synopsis

```sml
signature RATIONAL
structure Rational :> RATIONAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Rational`](../str/Rational.md) |  | [lib/rational/rational.sml](../../../../lib/rational/rational.sml) |

Arbitrary-precision exact rational numbers over [`IntInf.int`](../../basis/sig/INTEGER.md#type-int), maintained in
canonical reduced form with positive denominators.

Every value `r` of type [`t`](#type-t) satisfies `den r > 0`, `gcd (|num r|, den r) = 1`,
and `num r = 0` implies `den r = 1`. Because the representation is canonical,
structural equality `=` on [`t`](#type-t) agrees with mathematical equality.

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Constants and constructors](#constants-and-constructors) &middot;
[Inspection](#inspection) &middot;
[Arithmetic](#arithmetic) &middot;
[Ordering](#ordering) &middot;
[Rounding and conversions](#rounding-and-conversions)

## Interface

<pre>
signature RATIONAL =
sig
  eqtype <a href="#type-t">t</a>
  exception <a href="#exn-divbyzero">DivByZero</a>
  val <a href="#val-zero">zero</a> : t
  val <a href="#val-one">one</a> : t
  val <a href="#val-fromint">fromInt</a> : int -&gt; t
  val <a href="#val-fromintinf">fromIntInf</a> : IntInf.int -&gt; t
  val <a href="#val-make">make</a> : IntInf.int * IntInf.int -&gt; t
  val <a href="#val-num">num</a> : t -&gt; IntInf.int
  val <a href="#val-den">den</a> : t -&gt; IntInf.int
  val <a href="#val-isint">isInt</a> : t -&gt; bool
  val <a href="#val-iszero">isZero</a> : t -&gt; bool
  val <a href="#val-sign">sign</a> : t -&gt; int
  val <a href="#val-op-plus">+</a> : t * t -&gt; t
  val <a href="#val-op-minus">-</a> : t * t -&gt; t
  val <a href="#val-op-star">*</a> : t * t -&gt; t
  val <a href="#val-op-slash">/</a> : t * t -&gt; t
  val <a href="#val-op-tilde">~</a> : t -&gt; t
  val <a href="#val-abs">abs</a> : t -&gt; t
  val <a href="#val-inv">inv</a> : t -&gt; t
  val <a href="#val-pow">pow</a> : t * int -&gt; t
  val <a href="#val-compare">compare</a> : t * t -&gt; order
  val <a href="#val-op-lt">&lt;</a> : t * t -&gt; bool
  val <a href="#val-op-lt-eq">&lt;=</a> : t * t -&gt; bool
  val <a href="#val-op-gt">&gt;</a> : t * t -&gt; bool
  val <a href="#val-op-gt-eq">&gt;=</a> : t * t -&gt; bool
  val <a href="#val-min">min</a> : t * t -&gt; t
  val <a href="#val-max">max</a> : t * t -&gt; t
  val <a href="#val-floor">floor</a> : t -&gt; IntInf.int
  val <a href="#val-ceil">ceil</a> : t -&gt; IntInf.int
  val <a href="#val-trunc">trunc</a> : t -&gt; IntInf.int
  val <a href="#val-round">round</a> : t -&gt; IntInf.int
  val <a href="#val-gcd">gcd</a> : IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-lcm">lcm</a> : IntInf.int * IntInf.int -&gt; IntInf.int
  val <a href="#val-toreal">toReal</a> : t -&gt; real
  val <a href="#val-toreal32">toReal32</a> : t -&gt; Real32.real
  val <a href="#val-fromrealexact">fromRealExact</a> : real -&gt; t option
  val <a href="#val-rationalize">rationalize</a> : real * real -&gt; t option
  val <a href="#val-rationalizeexact">rationalizeExact</a> : t * t -&gt; t option
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-fromstring">fromString</a> : string -&gt; t option
end
</pre>

## Types and exceptions

### <a name="type-t"></a>`t`

```sml
eqtype t
```

The type of canonical exact rational numbers, admitting structural equality.

### <a name="exn-divbyzero"></a>`DivByZero`

```sml
exception DivByZero
```

Raised when constructing a rational with denominator zero or dividing by zero.

## Constants and constructors

### <a name="val-zero"></a>`zero`

```sml
val zero : t
```

The rational number zero (`0/1`).

### <a name="val-one"></a>`one`

```sml
val one : t
```

The rational number one (`1/1`).

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : int -> t
```

`fromInt n` is the integer `n` as a rational number `n/1`.

**Example** `toString (fromInt ~7) = "-7"`

### <a name="val-fromintinf"></a>`fromIntInf`

```sml
val fromIntInf : IntInf.int -> t
```

`fromIntInf n` is the arbitrary-precision integer `n` as a rational `n/1`.

### <a name="val-make"></a>`make`

```sml
val make : IntInf.int * IntInf.int -> t
```

`make (p, q)` is the canonical reduced rational representing `p / q`.

**Raises** [`DivByZero`](#exn-divbyzero) if `q` is zero.

**Example** `toString (make (IntInf.fromInt 6, IntInf.fromInt ~4)) = "-3/2"`

## Inspection

### <a name="val-num"></a>`num`

```sml
val num : t -> IntInf.int
```

`num r` is the signed numerator of `r` in canonical reduced form.

**Example** `num (make (IntInf.fromInt 6, IntInf.fromInt ~4)) = IntInf.fromInt ~3`

### <a name="val-den"></a>`den`

```sml
val den : t -> IntInf.int
```

`den r` is the strictly positive denominator of `r` in canonical reduced form.

**Example** `den (make (IntInf.fromInt 6, IntInf.fromInt ~4)) = IntInf.fromInt 2`

### <a name="val-isint"></a>`isInt`

```sml
val isInt : t -> bool
```

`isInt r` is `true` when `r` is an integer (`den r = 1`).

**Example** `isInt (fromInt 3) andalso not (isInt (make (IntInf.fromInt 3, IntInf.fromInt 2)))`

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : t -> bool
```

`isZero r` is `true` when `r` equals [`zero`](#val-zero).

**Example** `isZero zero andalso not (isZero one)`

### <a name="val-sign"></a>`sign`

```sml
val sign : t -> int
```

`sign r` is `~1`, `0`, or `1` as `r` is negative, zero, or positive.

**Example** `sign (fromInt ~5) = ~1 andalso sign zero = 0 andalso sign one = 1`

## Arithmetic

### <a name="val-op-plus"></a>`+`

```sml
val + : t * t -> t
```

`x + y` is the exact sum of `x` and `y`.

**Example** `toString (make (IntInf.fromInt 1, IntInf.fromInt 2) + make (IntInf.fromInt 1, IntInf.fromInt 3)) = "5/6"`

### <a name="val-op-minus"></a>`-`

```sml
val - : t * t -> t
```

`x - y` is the exact difference of `x` and `y`.

**Example** `toString (make (IntInf.fromInt 1, IntInf.fromInt 2) - make (IntInf.fromInt 1, IntInf.fromInt 3)) = "1/6"`

### <a name="val-op-star"></a>`*`

```sml
val * : t * t -> t
```

`x * y` is the exact product of `x` and `y`.

**Example** `toString (make (IntInf.fromInt 2, IntInf.fromInt 3) * make (IntInf.fromInt 9, IntInf.fromInt 4)) = "3/2"`

### <a name="val-op-slash"></a>`/`

```sml
val / : t * t -> t
```

`x / y` is the exact quotient of `x` divided by `y`.

**Raises** [`DivByZero`](#exn-divbyzero) if `y` is zero.

**Example** `toString (make (IntInf.fromInt 2, IntInf.fromInt 3) / make (IntInf.fromInt 4, IntInf.fromInt 9)) = "3/2"`

### <a name="val-op-tilde"></a>`~`

```sml
val ~ : t -> t
```

`~x` is the additive inverse of `x`.

**Example** `~ (fromInt 3) = fromInt ~3`

### <a name="val-abs"></a>`abs`

```sml
val abs : t -> t
```

`abs x` is the non-negative magnitude of `x`.

**Example** `abs (fromInt ~4) = fromInt 4`

### <a name="val-inv"></a>`inv`

```sml
val inv : t -> t
```

`inv x` is the multiplicative inverse `1 / x`.

**Raises** [`DivByZero`](#exn-divbyzero) if `x` is zero.

**Example** `toString (inv (make (IntInf.fromInt ~2, IntInf.fromInt 3))) = "-3/2"`

### <a name="val-pow"></a>`pow`

```sml
val pow : t * int -> t
```

`pow (x, n)` is `x` raised to the integer power `n`, with `pow (x, 0) = one`.

Negative exponents invert `x` before exponentiating.

**Raises** [`DivByZero`](#exn-divbyzero) if `x` is zero and `n` is negative.

**Example** `toString (pow (make (IntInf.fromInt 2, IntInf.fromInt 3), ~2)) = "9/4"`

## Ordering

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (x, y)` compares `x` and `y` in the standard total order on rationals.

**Example** `compare (make (IntInf.fromInt 1, IntInf.fromInt 3), make (IntInf.fromInt 1, IntInf.fromInt 2)) = LESS`

### <a name="val-op-lt"></a>`<`

```sml
val < : t * t -> bool
```

`x < y` is `true` when `x` is strictly less than `y`.

### <a name="val-op-lt-eq"></a>`<=`

```sml
val <= : t * t -> bool
```

`x <= y` is `true` when `x` is less than or equal to `y`.

### <a name="val-op-gt"></a>`>`

```sml
val > : t * t -> bool
```

`x > y` is `true` when `x` is strictly greater than `y`.

### <a name="val-op-gt-eq"></a>`>=`

```sml
val >= : t * t -> bool
```

`x >= y` is `true` when `x` is greater than or equal to `y`.

### <a name="val-min"></a>`min`

```sml
val min : t * t -> t
```

`min (x, y)` is the smaller of `x` and `y`.

### <a name="val-max"></a>`max`

```sml
val max : t * t -> t
```

`max (x, y)` is the larger of `x` and `y`.

## Rounding and conversions

### <a name="val-floor"></a>`floor`

```sml
val floor : t -> IntInf.int
```

`floor x` is the greatest integer less than or equal to `x`.

**Example** `floor (make (IntInf.fromInt ~7, IntInf.fromInt 2)) = IntInf.fromInt ~4`

### <a name="val-ceil"></a>`ceil`

```sml
val ceil : t -> IntInf.int
```

`ceil x` is the least integer greater than or equal to `x`.

**Example** `ceil (make (IntInf.fromInt 7, IntInf.fromInt 2)) = IntInf.fromInt 4`

### <a name="val-trunc"></a>`trunc`

```sml
val trunc : t -> IntInf.int
```

`trunc x` is `x` rounded toward zero to an integer.

**Example** `trunc (make (IntInf.fromInt ~7, IntInf.fromInt 2)) = IntInf.fromInt ~3`

### <a name="val-round"></a>`round`

```sml
val round : t -> IntInf.int
```

`round x` is the integer nearest to `x`, breaking half-integer ties to even.

**Example** `round (make (IntInf.fromInt 5, IntInf.fromInt 2)) = IntInf.fromInt 2`

### <a name="val-gcd"></a>`gcd`

```sml
val gcd : IntInf.int * IntInf.int -> IntInf.int
```

`gcd (a, b)` is the non-negative greatest common divisor of `a` and `b`, with `gcd (0, 0) = 0`.

**Example** `gcd (IntInf.fromInt ~12, IntInf.fromInt 18) = IntInf.fromInt 6`

### <a name="val-lcm"></a>`lcm`

```sml
val lcm : IntInf.int * IntInf.int -> IntInf.int
```

`lcm (a, b)` is the non-negative least common multiple of `a` and `b`, with `lcm (0, b) = 0`.

**Example** `lcm (IntInf.fromInt ~4, IntInf.fromInt 6) = IntInf.fromInt 12`

### <a name="val-toreal"></a>`toReal`

```sml
val toReal : t -> real
```

`toReal x` is the IEEE-754 binary64 floating-point value nearest to `x`.

Uses bit-length scaling and single nearest-even rounding so large
numerators and denominators do not spuriously overflow.

**Example** `Real.== (toReal (make (IntInf.fromInt 3, IntInf.fromInt 4)), 0.75)`

### <a name="val-toreal32"></a>`toReal32`

```sml
val toReal32 : t -> Real32.real
```

`toReal32 x` is the IEEE-754 binary32 floating-point value nearest to `x`.

Uses bit-length scaling and single nearest-even rounding directly to
binary32 without intermediate binary64 double-rounding.

**Example** `Real32.== (toReal32 (make (IntInf.fromInt 3, IntInf.fromInt 4)), Real32.fromLarge IEEEReal.TO_NEAREST 0.75)`

### <a name="val-fromrealexact"></a>`fromRealExact`

```sml
val fromRealExact : real -> t option
```

`fromRealExact x` is the exact rational value of the finite binary64 `x`, or `NONE` for NaN and infinities.

Decomposes `x` exactly via [`Real.toManExp`](../../basis/sig/REAL.md#val-tomanexp), handling normal and subnormal
values without rounding loss.

**Example** `fromRealExact 0.75 = SOME (make (IntInf.fromInt 3, IntInf.fromInt 4))`

### <a name="val-rationalize"></a>`rationalize`

```sml
val rationalize : real * real -> t option
```

`rationalize (x, eps)` is the simplest rational within `eps` of `x`, or `NONE` on invalid inputs.

Returns `NONE` when `x` or `eps` is non-finite or `eps` is negative.
Otherwise returns the unique fraction `p/q` in `[x - eps, x + eps]`
minimizing `q > 0` and then `|p|`, computed via continued fractions.

**Example** `Option.map toString (rationalize (3.141592653589793, 1.0E~6)) = SOME "355/113"`

### <a name="val-rationalizeexact"></a>`rationalizeExact`

```sml
val rationalizeExact : t * t -> t option
```

`rationalizeExact (x, eps)` is the simplest rational within `eps` of `x`, or `NONE` if `eps` is negative.

Returns `NONE` when `eps < zero`. Otherwise returns the unique fraction
`p/q` in `[x - eps, x + eps]` minimizing `q > 0` and then `|p|`,
computed via continued fractions.

**Example** `Option.map toString (rationalizeExact (make (IntInf.fromInt 3, IntInf.fromInt 10), make (IntInf.fromInt 1, IntInf.fromInt 10))) = SOME "1/3"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString x` formats `x` as `"p"` when integral or `"p/q"` otherwise, using ASCII `"-"` for negatives.

**Example** `toString (make (IntInf.fromInt ~3, IntInf.fromInt 4)) = "-3/4"`

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : string -> t option
```

`fromString s` parses a rational from `s`, returning `NONE` if malformed or if the denominator is zero.

Accepts optional leading and trailing whitespace, leading `"+"`, `"-"`,
or `"~"` signs, integer form `"p"`, fraction form `"p/q"`, and Prolog
rational form `"p r q"` or `"prq"`.

**Example** `Option.map toString (fromString " ~6 / 4 ") = SOME "-3/2"`

---

<sub>Generated by runedoc from lib/rational/rational\_sig.sml; do not edit.</sub>
