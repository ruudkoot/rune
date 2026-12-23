# signature REAL_ELEM

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **REAL_ELEM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/real\_elem\_sig.sml](../../../../../lib/math/realinf/real_elem_sig.sml) |

## Synopsis

```sml
signature REAL_ELEM
structure RealElem :> REAL_ELEM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RealElem`](../str/RealElem.md) |  | [lib/math/realinf/real\_elem.sml](../../../../../lib/math/realinf/real_elem.sml) |

Rigorous real elementary functions on [`RealBall.t`](../sig/REAL_BALL.md#type-t) using range reduction,
Paterson-Stockmeyer rectangular splitting, binary splitting, and AGM.

## Contents

[Exponential, logarithmic, power and AGM](#exponential-logarithmic-power-and-agm) &middot;
[Trigonometric functions](#trigonometric-functions) &middot;
[Inverse trigonometric functions](#inverse-trigonometric-functions) &middot;
[Hyperbolic and inverse hyperbolic functions](#hyperbolic-and-inverse-hyperbolic-functions)

## Interface

<pre>
signature REAL_ELEM =
sig
  val <a href="#val-exp">exp</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-expm1">expm1</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-exp2">exp2</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-exp10">exp10</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-ln">ln</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-log1p">log1p</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-log2">log2</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-log10">log10</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-logbase">logBase</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-pow">pow</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-agm">agm</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-sin">sin</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-cos">cos</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-sincos">sinCos</a> : int -&gt; RealBall.t -&gt; RealBall.t * RealBall.t
  val <a href="#val-tan">tan</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-cot">cot</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-sec">sec</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-csc">csc</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-sinpi">sinPi</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-cospi">cosPi</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-sincospi">sinCosPi</a> : int -&gt; RealBall.t -&gt; RealBall.t * RealBall.t
  val <a href="#val-tanpi">tanPi</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-sinc">sinc</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-sincpi">sincPi</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-asin">asin</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-acos">acos</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-atan">atan</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-atan2">atan2</a> : int -&gt; RealBall.t * RealBall.t -&gt; RealBall.t
  val <a href="#val-acot">acot</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-asec">asec</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-acsc">acsc</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-sinh">sinh</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-cosh">cosh</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-sinhcosh">sinhCosh</a> : int -&gt; RealBall.t -&gt; RealBall.t * RealBall.t
  val <a href="#val-tanh">tanh</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-coth">coth</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-sech">sech</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-csch">csch</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-asinh">asinh</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-acosh">acosh</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-atanh">atanh</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-acoth">acoth</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-asech">asech</a> : int -&gt; RealBall.t -&gt; RealBall.t
  val <a href="#val-acsch">acsch</a> : int -&gt; RealBall.t -&gt; RealBall.t
end
</pre>

## Exponential, logarithmic, power and AGM

### <a name="val-exp"></a>`exp`

```sml
val exp : int -> RealBall.t -> RealBall.t
```

`exp prec x` computes a certified enclosure of `e^x` at `prec` bits.

**Example** `RealBall.containsInt (exp 64 RealBall.zero, IntInf.fromInt 1)`

### <a name="val-expm1"></a>`expm1`

```sml
val expm1 : int -> RealBall.t -> RealBall.t
```

`expm1 prec x` computes `e^x - 1` accurately without cancellation near zero.

### <a name="val-exp2"></a>`exp2`

```sml
val exp2 : int -> RealBall.t -> RealBall.t
```

`exp2 prec x` computes `2^x` at `prec` bits.

### <a name="val-exp10"></a>`exp10`

```sml
val exp10 : int -> RealBall.t -> RealBall.t
```

`exp10 prec x` computes `10^x` at `prec` bits.

### <a name="val-ln"></a>`ln`

```sml
val ln : int -> RealBall.t -> RealBall.t
```

`ln prec x` computes the natural logarithm `ln x` (`indeterminate` if `x` is not strictly positive).

### <a name="val-log1p"></a>`log1p`

```sml
val log1p : int -> RealBall.t -> RealBall.t
```

`log1p prec x` computes `ln (1 + x)` accurately without cancellation near zero.

### <a name="val-log2"></a>`log2`

```sml
val log2 : int -> RealBall.t -> RealBall.t
```

`log2 prec x` computes the base-2 logarithm of `x`.

### <a name="val-log10"></a>`log10`

```sml
val log10 : int -> RealBall.t -> RealBall.t
```

`log10 prec x` computes the base-10 logarithm of `x`.

### <a name="val-logbase"></a>`logBase`

```sml
val logBase : int -> RealBall.t * RealBall.t -> RealBall.t
```

`logBase prec (base, x)` computes `ln x / ln base`.

### <a name="val-pow"></a>`pow`

```sml
val pow : int -> RealBall.t * RealBall.t -> RealBall.t
```

`pow prec (x, y)` computes `x^y` for positive `x` (or exact integer `y`).

### <a name="val-agm"></a>`agm`

```sml
val agm : int -> RealBall.t * RealBall.t -> RealBall.t
```

`agm prec (a, b)` computes the real arithmetic-geometric mean `AGM(a, b)` for non-negative `a`, `b`.

## Trigonometric functions

### <a name="val-sin"></a>`sin`

```sml
val sin : int -> RealBall.t -> RealBall.t
```

`sin prec x` computes a certified enclosure of `sin x` (radians).

### <a name="val-cos"></a>`cos`

```sml
val cos : int -> RealBall.t -> RealBall.t
```

`cos prec x` computes a certified enclosure of `cos x` (radians).

### <a name="val-sincos"></a>`sinCos`

```sml
val sinCos : int -> RealBall.t -> RealBall.t * RealBall.t
```

`sinCos prec x` computes `(sin x, cos x)` simultaneously in one range reduction.

### <a name="val-tan"></a>`tan`

```sml
val tan : int -> RealBall.t -> RealBall.t
```

`tan prec x` computes `tan x`, returning `indeterminate` if `x` encloses an odd multiple of `pi / 2`.

### <a name="val-cot"></a>`cot`

```sml
val cot : int -> RealBall.t -> RealBall.t
```

`cot prec x` computes `cot x = cos x / sin x`.

### <a name="val-sec"></a>`sec`

```sml
val sec : int -> RealBall.t -> RealBall.t
```

`sec prec x` computes `sec x = 1 / cos x`.

### <a name="val-csc"></a>`csc`

```sml
val csc : int -> RealBall.t -> RealBall.t
```

`csc prec x` computes `csc x = 1 / sin x`.

### <a name="val-sinpi"></a>`sinPi`

```sml
val sinPi : int -> RealBall.t -> RealBall.t
```

`sinPi prec x` computes `sin (pi * x)` exactly at integers and half-integers.

### <a name="val-cospi"></a>`cosPi`

```sml
val cosPi : int -> RealBall.t -> RealBall.t
```

`cosPi prec x` computes `cos (pi * x)` exactly at integers and half-integers.

### <a name="val-sincospi"></a>`sinCosPi`

```sml
val sinCosPi : int -> RealBall.t -> RealBall.t * RealBall.t
```

`sinCosPi prec x` computes `(sin (pi * x), cos (pi * x))` simultaneously.

### <a name="val-tanpi"></a>`tanPi`

```sml
val tanPi : int -> RealBall.t -> RealBall.t
```

`tanPi prec x` computes `tan (pi * x)` exactly at integers.

### <a name="val-sinc"></a>`sinc`

```sml
val sinc : int -> RealBall.t -> RealBall.t
```

`sinc prec x` computes the unnormalized cardinal sine `sin x / x` (`1` at `0`).

### <a name="val-sincpi"></a>`sincPi`

```sml
val sincPi : int -> RealBall.t -> RealBall.t
```

`sincPi prec x` computes the normalized cardinal sine `sin (pi * x) / (pi * x)` (`1` at `0`).

## Inverse trigonometric functions

### <a name="val-asin"></a>`asin`

```sml
val asin : int -> RealBall.t -> RealBall.t
```

`asin prec x` computes `arcsin x` in `[-pi/2, pi/2]` (`indeterminate` if `x` leaves `[-1, 1]`).

### <a name="val-acos"></a>`acos`

```sml
val acos : int -> RealBall.t -> RealBall.t
```

`acos prec x` computes `arccos x` in `[0, pi]` accurately near `1`.

### <a name="val-atan"></a>`atan`

```sml
val atan : int -> RealBall.t -> RealBall.t
```

`atan prec x` computes `arctan x` in `(-pi/2, pi/2)`.

### <a name="val-atan2"></a>`atan2`

```sml
val atan2 : int -> RealBall.t * RealBall.t -> RealBall.t
```

`atan2 prec (y, x)` computes the quadrant-aware angle in `(-pi, pi]`.

### <a name="val-acot"></a>`acot`

```sml
val acot : int -> RealBall.t -> RealBall.t
```

`acot prec x` computes `arccot x = atan (1 / x)` for positive `x` and principal DLMF convention.

### <a name="val-asec"></a>`asec`

```sml
val asec : int -> RealBall.t -> RealBall.t
```

`asec prec x` computes `arcsec x = acos (1 / x)` for `|x| >= 1`.

### <a name="val-acsc"></a>`acsc`

```sml
val acsc : int -> RealBall.t -> RealBall.t
```

`acsc prec x` computes `arccsc x = asin (1 / x)` for `|x| >= 1`.

## Hyperbolic and inverse hyperbolic functions

### <a name="val-sinh"></a>`sinh`

```sml
val sinh : int -> RealBall.t -> RealBall.t
```

`sinh prec x` computes `sinh x = (e^x - e^(-x)) / 2`.

### <a name="val-cosh"></a>`cosh`

```sml
val cosh : int -> RealBall.t -> RealBall.t
```

`cosh prec x` computes `cosh x = (e^x + e^(-x)) / 2`.

### <a name="val-sinhcosh"></a>`sinhCosh`

```sml
val sinhCosh : int -> RealBall.t -> RealBall.t * RealBall.t
```

`sinhCosh prec x` computes `(sinh x, cosh x)` simultaneously.

### <a name="val-tanh"></a>`tanh`

```sml
val tanh : int -> RealBall.t -> RealBall.t
```

`tanh prec x` computes `tanh x` without overflow at large `|x|`.

### <a name="val-coth"></a>`coth`

```sml
val coth : int -> RealBall.t -> RealBall.t
```

`coth prec x` computes `coth x = cosh x / sinh x`.

### <a name="val-sech"></a>`sech`

```sml
val sech : int -> RealBall.t -> RealBall.t
```

`sech prec x` computes `sech x = 1 / cosh x`.

### <a name="val-csch"></a>`csch`

```sml
val csch : int -> RealBall.t -> RealBall.t
```

`csch prec x` computes `csch x = 1 / sinh x`.

### <a name="val-asinh"></a>`asinh`

```sml
val asinh : int -> RealBall.t -> RealBall.t
```

`asinh prec x` computes `arsinh x = ln (x + sqrt (x^2 + 1))`.

### <a name="val-acosh"></a>`acosh`

```sml
val acosh : int -> RealBall.t -> RealBall.t
```

`acosh prec x` computes `arcosh x` for `x >= 1`.

### <a name="val-atanh"></a>`atanh`

```sml
val atanh : int -> RealBall.t -> RealBall.t
```

`atanh prec x` computes `artanh x` for `x in (-1, 1)`.

### <a name="val-acoth"></a>`acoth`

```sml
val acoth : int -> RealBall.t -> RealBall.t
```

`acoth prec x` computes `arcoth x` for `|x| > 1`.

### <a name="val-asech"></a>`asech`

```sml
val asech : int -> RealBall.t -> RealBall.t
```

`asech prec x` computes `arsech x` for `x in (0, 1]`.

### <a name="val-acsch"></a>`acsch`

```sml
val acsch : int -> RealBall.t -> RealBall.t
```

`acsch prec x` computes `arcsch x` for `x <> 0`.

---

<sub>Generated by runedoc from lib/math/realinf/real\_elem\_sig.sml; do not edit.</sub>
