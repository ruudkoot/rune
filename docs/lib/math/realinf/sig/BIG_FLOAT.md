# signature BIG_FLOAT

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **BIG_FLOAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 58 of 58 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/big\_float\_sig.sml](../../../../../lib/math/realinf/big_float_sig.sml) |

## Synopsis

```sml
signature BIG_FLOAT
structure BigFloat :> BIG_FLOAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BigFloat`](../str/BigFloat.md) |  | [lib/math/realinf/big\_float.sml](../../../../../lib/math/realinf/big_float.sml) |

Canonical arbitrary-precision dyadic floating-point numbers with explicit bit
precision and all five IEEE-754 rounding modes.

Every finite nonzero value is normalized as `man * 2^exp` with odd `man` and
unbounded `exp : IntInf.int`. Arithmetic operations never rely on hidden
global precision state.

**Equivalents** MPFR `mpfr_t`; FLINT `arf_t`.

## Contents

[Types](#types) &middot;
[Operational defaults](#operational-defaults) &middot;
[Constants and constructors](#constants-and-constructors) &middot;
[Classification, inspection and ordering](#classification-inspection-and-ordering) &middot;
[Correctly rounded arithmetic](#correctly-rounded-arithmetic) &middot;
[Integral rounding and conversions](#integral-rounding-and-conversions) &middot;
[Formatting](#formatting)

## Interface

<pre>
signature BIG_FLOAT =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-rounding">rounding</a> =
      <a href="#con-tonearesteven">ToNearestEven</a>
    | <a href="#con-toposinf">ToPosInf</a>
    | <a href="#con-toneginf">ToNegInf</a>
    | <a href="#con-tozero">ToZero</a>
    | <a href="#con-awayfromzero">AwayFromZero</a>
  datatype <a href="#type-class">class</a> =
      <a href="#con-classzero">ClassZero</a>
    | <a href="#con-classfinite">ClassFinite</a>
    | <a href="#con-classposinf">ClassPosInf</a>
    | <a href="#con-classneginf">ClassNegInf</a>
    | <a href="#con-classnan">ClassNan</a>
  val <a href="#val-maxprecbits">maxPrecBits</a> : int
  val <a href="#val-maxexpbits">maxExpBits</a> : IntInf.int
  val <a href="#val-zero">zero</a> : t
  val <a href="#val-one">one</a> : t
  val <a href="#val-negone">negOne</a> : t
  val <a href="#val-posinf">posInf</a> : t
  val <a href="#val-neginf">negInf</a> : t
  val <a href="#val-nan">nan</a> : t
  val <a href="#val-fromint">fromInt</a> : int -&gt; t
  val <a href="#val-fromintinf">fromIntInf</a> : IntInf.int -&gt; t
  val <a href="#val-frommanexp">fromManExp</a> : IntInf.int * IntInf.int -&gt; t
  val <a href="#val-from2exp">from2Exp</a> : IntInf.int -&gt; t
  val <a href="#val-fromrealexact">fromRealExact</a> : real -&gt; t
  val <a href="#val-fromrational">fromRational</a> : int * rounding * Rational.t -&gt; t
  val <a href="#val-fromstring">fromString</a> : int * rounding * string -&gt; t option
  val <a href="#val-classof">classOf</a> : t -&gt; class
  val <a href="#val-iszero">isZero</a> : t -&gt; bool
  val <a href="#val-isfinite">isFinite</a> : t -&gt; bool
  val <a href="#val-isinf">isInf</a> : t -&gt; bool
  val <a href="#val-isnan">isNan</a> : t -&gt; bool
  val <a href="#val-sign">sign</a> : t -&gt; int
  val <a href="#val-tomanexp">toManExp</a> : t -&gt; {<a href="#fld-tomanexp.man">man</a> : IntInf.int, <a href="#fld-tomanexp.exp">exp</a> : IntInf.int} option
  val <a href="#val-bitlength">bitLength</a> : t -&gt; int
  val <a href="#val-magupper">magUpper</a> : t -&gt; Mag.t
  val <a href="#val-maglower">magLower</a> : t -&gt; Mag.t
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-same">same</a> : t * t -&gt; bool
  val <a href="#val-compare">compare</a> : t * t -&gt; order
  val <a href="#val-lt">lt</a> : t * t -&gt; bool
  val <a href="#val-le">le</a> : t * t -&gt; bool
  val <a href="#val-gt">gt</a> : t * t -&gt; bool
  val <a href="#val-ge">ge</a> : t * t -&gt; bool
  val <a href="#val-min">min</a> : t * t -&gt; t
  val <a href="#val-max">max</a> : t * t -&gt; t
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-abs">abs</a> : t -&gt; t
  val <a href="#val-mul2exp">mul2Exp</a> : t * IntInf.int -&gt; t
  val <a href="#val-round">round</a> : int * rounding * t -&gt; t
  val <a href="#val-add">add</a> : int * rounding * t * t -&gt; t
  val <a href="#val-sub">sub</a> : int * rounding * t * t -&gt; t
  val <a href="#val-mul">mul</a> : int * rounding * t * t -&gt; t
  val <a href="#val-divide">divide</a> : int * rounding * t * t -&gt; t
  val <a href="#val-inv">inv</a> : int * rounding * t -&gt; t
  val <a href="#val-sqr">sqr</a> : int * rounding * t -&gt; t
  val <a href="#val-sqrt">sqrt</a> : int * rounding * t -&gt; t
  val <a href="#val-fma">fma</a> : int * rounding * t * t * t -&gt; t
  val <a href="#val-floor">floor</a> : t -&gt; IntInf.int
  val <a href="#val-ceil">ceil</a> : t -&gt; IntInf.int
  val <a href="#val-trunc">trunc</a> : t -&gt; IntInf.int
  val <a href="#val-roundint">roundInt</a> : t -&gt; IntInf.int
  val <a href="#val-torational">toRational</a> : t -&gt; Rational.t option
  val <a href="#val-toreal">toReal</a> : rounding * t -&gt; real
  val <a href="#val-todecimalstring">toDecimalString</a> : int * rounding * t -&gt; string
  val <a href="#val-tohexstring">toHexString</a> : t -&gt; string
  val <a href="#val-pretty">pretty</a> : int * t -&gt; Compiler.pretty
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Arbitrary-precision dyadic float (`Zero`, finite odd-mantissa `man * 2^exp`, `+/-inf`, or `NaN`).

### <a name="type-rounding"></a>`rounding`

```sml
datatype rounding =
    ToNearestEven
  | ToPosInf
  | ToNegInf
  | ToZero
  | AwayFromZero
```

All five IEEE-754 rounding directions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tonearesteven"></a>`ToNearestEven` |  | Round to nearest representable value, ties to even significand. |
| <a name="con-toposinf"></a>`ToPosInf` |  | Round toward `+infinity` (ceiling). |
| <a name="con-toneginf"></a>`ToNegInf` |  | Round toward `-infinity` (floor). |
| <a name="con-tozero"></a>`ToZero` |  | Round toward zero (truncation). |
| <a name="con-awayfromzero"></a>`AwayFromZero` |  | Round away from zero. |

### <a name="type-class"></a>`class`

```sml
datatype class =
    ClassZero
  | ClassFinite
  | ClassPosInf
  | ClassNegInf
  | ClassNan
```

Value classification of a [`BigFloat.t`](#type-t).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-classzero"></a>`ClassZero` |  | Exact zero. |
| <a name="con-classfinite"></a>`ClassFinite` |  | Nonzero finite dyadic rational `man * 2^exp`. |
| <a name="con-classposinf"></a>`ClassPosInf` |  | Positive infinity. |
| <a name="con-classneginf"></a>`ClassNegInf` |  | Negative infinity. |
| <a name="con-classnan"></a>`ClassNan` |  | Not a number. |

## Operational defaults

### <a name="val-maxprecbits"></a>`maxPrecBits`

```sml
val maxPrecBits : int
```

Maximum bit precision permitted by default (`1048576` bits).

### <a name="val-maxexpbits"></a>`maxExpBits`

```sml
val maxExpBits : IntInf.int
```

Maximum decimal/binary exponent magnitude permitted during parsing (`1000000000`).

## Constants and constructors

### <a name="val-zero"></a>`zero`

```sml
val zero : t
```

Exact zero (`0`).

### <a name="val-one"></a>`one`

```sml
val one : t
```

Exact one (`1`).

### <a name="val-negone"></a>`negOne`

```sml
val negOne : t
```

Exact minus one (`~1`).

### <a name="val-posinf"></a>`posInf`

```sml
val posInf : t
```

Positive infinity (`+inf`).

### <a name="val-neginf"></a>`negInf`

```sml
val negInf : t
```

Negative infinity (`-inf`).

### <a name="val-nan"></a>`nan`

```sml
val nan : t
```

Quiet not-a-number (`NaN`).

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : int -> t
```

`fromInt n` constructs the exact dyadic value `n`.

**Example** `toDecimalString (6, ToNearestEven, fromInt ~42) = "-42"`

### <a name="val-fromintinf"></a>`fromIntInf`

```sml
val fromIntInf : IntInf.int -> t
```

`fromIntInf n` constructs the exact dyadic value `n`.

### <a name="val-frommanexp"></a>`fromManExp`

```sml
val fromManExp : IntInf.int * IntInf.int -> t
```

`fromManExp (man, exp)` constructs the exact canonical dyadic `man * 2^exp`.

### <a name="val-from2exp"></a>`from2Exp`

```sml
val from2Exp : IntInf.int -> t
```

`from2Exp e` constructs the exact power of two `2^e`.

### <a name="val-fromrealexact"></a>`fromRealExact`

```sml
val fromRealExact : real -> t
```

`fromRealExact x` converts IEEE-754 binary64 `x` losslessly to a [`BigFloat.t`](#type-t).

### <a name="val-fromrational"></a>`fromRational`

```sml
val fromRational : int * rounding * Rational.t -> t
```

`fromRational (prec, mode, q)` rounds exact rational `q` once to `prec` bits in `mode`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` or `Budget` if `prec < 1` or `prec > maxPrecBits`.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : int * rounding * string -> t option
```

`fromString (prec, mode, s)` parses a decimal or hex float string and rounds once to `prec` bits.

Returns `NONE` if `s` is malformed or its exponent exceeds [`maxExpBits`](#val-maxexpbits).

## Classification, inspection and ordering

### <a name="val-classof"></a>`classOf`

```sml
val classOf : t -> class
```

`classOf x` returns the classification of `x`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : t -> bool
```

`isZero x` returns `true` iff `x` is exact zero.

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : t -> bool
```

`isFinite x` returns `true` iff `x` is zero or finite nonzero.

### <a name="val-isinf"></a>`isInf`

```sml
val isInf : t -> bool
```

`isInf x` returns `true` iff `x` is `+inf` or `-inf`.

### <a name="val-isnan"></a>`isNan`

```sml
val isNan : t -> bool
```

`isNan x` returns `true` iff `x` is `NaN`.

### <a name="val-sign"></a>`sign`

```sml
val sign : t -> int
```

`sign x` returns `~1`, `0`, or `1` as `x` is negative, zero, or positive.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is `NaN`.

### <a name="val-tomanexp"></a>`toManExp`

```sml
val toManExp : t -> {man : IntInf.int, exp : IntInf.int} option
```

`toManExp x` returns `SOME {man, exp}` with odd `man` for finite nonzero `x`, else `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tomanexp.man"></a>`man` | `IntInf.int` |  |
| <a name="fld-tomanexp.exp"></a>`exp` | `IntInf.int` |  |

### <a name="val-bitlength"></a>`bitLength`

```sml
val bitLength : t -> int
```

`bitLength x` returns the exact significant bit length of finite `x` (`0` for zero).

### <a name="val-magupper"></a>`magUpper`

```sml
val magUpper : t -> Mag.t
```

`magUpper x` returns an upper [`Mag.t`](../sig/MAG.md#type-t) bound on `|x|`.

### <a name="val-maglower"></a>`magLower`

```sml
val magLower : t -> Mag.t
```

`magLower x` returns a lower [`Mag.t`](../sig/MAG.md#type-t) bound on `|x|`.

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (x, y)` returns IEEE numerical equality (`false` if either operand is `NaN`).

### <a name="val-same"></a>`same`

```sml
val same : t * t -> bool
```

`same (x, y)` returns canonical structural equality (`same (nan, nan) = true`).

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (x, y)` compares two non-`NaN` floats totally.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if either operand is `NaN`.

### <a name="val-lt"></a>`lt`

```sml
val lt : t * t -> bool
```

`lt (x, y)` returns `true` iff `x < y` (false if either is `NaN`).

### <a name="val-le"></a>`le`

```sml
val le : t * t -> bool
```

`le (x, y)` returns `true` iff `x <= y` (false if either is `NaN`).

### <a name="val-gt"></a>`gt`

```sml
val gt : t * t -> bool
```

`gt (x, y)` returns `true` iff `x > y` (false if either is `NaN`).

### <a name="val-ge"></a>`ge`

```sml
val ge : t * t -> bool
```

`ge (x, y)` returns `true` iff `x >= y` (false if either is `NaN`).

### <a name="val-min"></a>`min`

```sml
val min : t * t -> t
```

`min (x, y)` returns the smaller of `x` and `y`, or `NaN` if either is `NaN`.

### <a name="val-max"></a>`max`

```sml
val max : t * t -> t
```

`max (x, y)` returns the larger of `x` and `y`, or `NaN` if either is `NaN`.

## Correctly rounded arithmetic

### <a name="val-neg"></a>`neg`

```sml
val neg : t -> t
```

`neg x` returns the exact additive inverse `-x`.

### <a name="val-abs"></a>`abs`

```sml
val abs : t -> t
```

`abs x` returns the exact magnitude `|x|`.

### <a name="val-mul2exp"></a>`mul2Exp`

```sml
val mul2Exp : t * IntInf.int -> t
```

`mul2Exp (x, e)` returns the exact product `x * 2^e`.

### <a name="val-round"></a>`round`

```sml
val round : int * rounding * t -> t
```

`round (prec, mode, x)` rounds `x` once to `prec` significant bits using `mode`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` or `Budget` if `prec < 1` or `prec > maxPrecBits`.

### <a name="val-add"></a>`add`

```sml
val add : int * rounding * t * t -> t
```

`add (prec, mode, x, y)` computes `x + y` with a single rounding to `prec` bits.

### <a name="val-sub"></a>`sub`

```sml
val sub : int * rounding * t * t -> t
```

`sub (prec, mode, x, y)` computes `x - y` with a single rounding to `prec` bits.

### <a name="val-mul"></a>`mul`

```sml
val mul : int * rounding * t * t -> t
```

`mul (prec, mode, x, y)` computes `x * y` with a single rounding to `prec` bits.

### <a name="val-divide"></a>`divide`

```sml
val divide : int * rounding * t * t -> t
```

`divide (prec, mode, x, y)` computes `x / y` with a single rounding to `prec` bits.

### <a name="val-inv"></a>`inv`

```sml
val inv : int * rounding * t -> t
```

`inv (prec, mode, x)` computes `1 / x` with a single rounding to `prec` bits.

### <a name="val-sqr"></a>`sqr`

```sml
val sqr : int * rounding * t -> t
```

`sqr (prec, mode, x)` computes `x^2` with a single rounding to `prec` bits.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : int * rounding * t -> t
```

`sqrt (prec, mode, x)` computes `sqrt x` with a single rounding to `prec` bits (`NaN` for `x < 0`).

### <a name="val-fma"></a>`fma`

```sml
val fma : int * rounding * t * t * t -> t
```

`fma (prec, mode, a, b, c)` computes `a * b + c` with a single rounding to `prec` bits.

## Integral rounding and conversions

### <a name="val-floor"></a>`floor`

```sml
val floor : t -> IntInf.int
```

`floor x` returns the greatest integer `<= x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is not finite, or `Budget` if exponent exceeds [`maxPrecBits`](#val-maxprecbits).

### <a name="val-ceil"></a>`ceil`

```sml
val ceil : t -> IntInf.int
```

`ceil x` returns the least integer `>= x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is not finite, or `Budget` if exponent exceeds [`maxPrecBits`](#val-maxprecbits).

### <a name="val-trunc"></a>`trunc`

```sml
val trunc : t -> IntInf.int
```

`trunc x` rounds finite `x` toward zero to an [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is not finite, or `Budget` if exponent exceeds [`maxPrecBits`](#val-maxprecbits).

### <a name="val-roundint"></a>`roundInt`

```sml
val roundInt : t -> IntInf.int
```

`roundInt x` rounds finite `x` to nearest integer, ties to even.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is not finite, or `Budget` if exponent exceeds [`maxPrecBits`](#val-maxprecbits).

### <a name="val-torational"></a>`toRational`

```sml
val toRational : t -> Rational.t option
```

`toRational x` converts finite `x` losslessly to a [`Rational.t`](../../../rational/sig/RATIONAL.md#type-t), or `NONE` if non-finite.

### <a name="val-toreal"></a>`toReal`

```sml
val toReal : rounding * t -> real
```

`toReal (mode, x)` rounds `x` once to IEEE-754 binary64 using `mode`.

## Formatting

### <a name="val-todecimalstring"></a>`toDecimalString`

```sml
val toDecimalString : int * rounding * t -> string
```

`toDecimalString (sigDigits, mode, x)` formats `x` in decimal with `sigDigits` significant digits.

### <a name="val-tohexstring"></a>`toHexString`

```sml
val toHexString : t -> string
```

`toHexString x` formats `x` losslessly as hexadecimal binary floating-point (`0x...p...`).

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int * t -> Compiler.pretty
```

`pretty (sigDigits, x)` builds a [`Compiler.pretty`](../../../basis/sig/COMPILER.md#type-pretty) document for REPL display of `x`.

---

<sub>Generated by runedoc from lib/math/realinf/big\_float\_sig.sml; do not edit.</sub>
