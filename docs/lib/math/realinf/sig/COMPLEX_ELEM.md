# signature COMPLEX_ELEM

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **COMPLEX_ELEM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/complex\_elem\_sig.sml](../../../../../lib/math/realinf/complex_elem_sig.sml) |

## Synopsis

```sml
signature COMPLEX_ELEM
structure ComplexElem :> COMPLEX_ELEM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ComplexElem`](../str/ComplexElem.md) |  | [lib/math/realinf/complex\_elem.sml](../../../../../lib/math/realinf/complex_elem.sml) |

Rigorous complex elementary functions on [`ComplexBall.t`](../sig/COMPLEX_BALL.md#type-t) following NIST DLMF
and Kahan (1987) principal branch cuts, with certified branch-cut crossing
detection.

## Contents

[Exponential, logarithmic, polar, power and AGM](#exponential-logarithmic-polar-power-and-agm) &middot;
[Complex trigonometric functions](#complex-trigonometric-functions) &middot;
[Complex inverse trigonometric functions](#complex-inverse-trigonometric-functions) &middot;
[Complex hyperbolic and inverse hyperbolic functions](#complex-hyperbolic-and-inverse-hyperbolic-functions)

## Interface

<pre>
signature COMPLEX_ELEM =
sig
  val <a href="#val-exp">exp</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-expm1">expm1</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-exppii">expPiI</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-polar">polar</a> : int -&gt; RealBall.t * RealBall.t -&gt; ComplexBall.t
  val <a href="#val-ln">ln</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-log1p">log1p</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-pow">pow</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-powreal">powReal</a> : int -&gt; ComplexBall.t * RealBall.t -&gt; ComplexBall.t
  val <a href="#val-agm">agm</a> : int -&gt; ComplexBall.t * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-sin">sin</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-cos">cos</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-sincos">sinCos</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t * ComplexBall.t
  val <a href="#val-tan">tan</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-cot">cot</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-sec">sec</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-csc">csc</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-sinpi">sinPi</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-cospi">cosPi</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-sincospi">sinCosPi</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t * ComplexBall.t
  val <a href="#val-tanpi">tanPi</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-sinc">sinc</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-sincpi">sincPi</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-asin">asin</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-acos">acos</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-atan">atan</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-acot">acot</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-sinh">sinh</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-cosh">cosh</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-sinhcosh">sinhCosh</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t * ComplexBall.t
  val <a href="#val-tanh">tanh</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-coth">coth</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-asinh">asinh</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-acosh">acosh</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-atanh">atanh</a> : int -&gt; ComplexBall.t -&gt; ComplexBall.t
end
</pre>

## Exponential, logarithmic, polar, power and AGM

### <a name="val-exp"></a>`exp`

```sml
val exp : int -> ComplexBall.t -> ComplexBall.t
```

`exp prec z` computes a certified enclosure of `e^z`.

**Example** `ComplexBall.contains (exp 64 ComplexBall.zero, ComplexBall.one)`

### <a name="val-expm1"></a>`expm1`

```sml
val expm1 : int -> ComplexBall.t -> ComplexBall.t
```

`expm1 prec z` computes `e^z - 1` accurately without cancellation near `0`.

### <a name="val-exppii"></a>`expPiI`

```sml
val expPiI : int -> ComplexBall.t -> ComplexBall.t
```

`expPiI prec z` computes `e^(i * pi * z)` exactly at integers and half-integers.

### <a name="val-polar"></a>`polar`

```sml
val polar : int -> RealBall.t * RealBall.t -> ComplexBall.t
```

`polar prec (r, theta)` constructs `r * (cos theta + i * sin theta)`.

### <a name="val-ln"></a>`ln`

```sml
val ln : int -> ComplexBall.t -> ComplexBall.t
```

`ln prec z` computes the principal complex logarithm with branch cut along `(-inf, 0]`.

### <a name="val-log1p"></a>`log1p`

```sml
val log1p : int -> ComplexBall.t -> ComplexBall.t
```

`log1p prec z` computes `ln (1 + z)` accurately near `0` with branch cut along `(-inf, -1]`.

### <a name="val-pow"></a>`pow`

```sml
val pow : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`pow prec (z, w)` computes the principal complex power `z^w = exp (w * ln z)`.

### <a name="val-powreal"></a>`powReal`

```sml
val powReal : int -> ComplexBall.t * RealBall.t -> ComplexBall.t
```

`powReal prec (z, p)` computes the principal complex power `z^p` for real exponent `p`.

### <a name="val-agm"></a>`agm`

```sml
val agm : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t
```

`agm prec (a, b)` computes the optimal-sign complex arithmetic-geometric mean `AGM(a, b)`.

## Complex trigonometric functions

### <a name="val-sin"></a>`sin`

```sml
val sin : int -> ComplexBall.t -> ComplexBall.t
```

`sin prec z` computes the complex sine of `z`.

### <a name="val-cos"></a>`cos`

```sml
val cos : int -> ComplexBall.t -> ComplexBall.t
```

`cos prec z` computes the complex cosine of `z`.

### <a name="val-sincos"></a>`sinCos`

```sml
val sinCos : int -> ComplexBall.t -> ComplexBall.t * ComplexBall.t
```

`sinCos prec z` computes `(sin z, cos z)` simultaneously.

### <a name="val-tan"></a>`tan`

```sml
val tan : int -> ComplexBall.t -> ComplexBall.t
```

`tan prec z` computes the complex tangent without overflow at large `|Im z|`.

### <a name="val-cot"></a>`cot`

```sml
val cot : int -> ComplexBall.t -> ComplexBall.t
```

`cot prec z` computes `cot z = cos z / sin z`.

### <a name="val-sec"></a>`sec`

```sml
val sec : int -> ComplexBall.t -> ComplexBall.t
```

`sec prec z` computes `sec z = 1 / cos z`.

### <a name="val-csc"></a>`csc`

```sml
val csc : int -> ComplexBall.t -> ComplexBall.t
```

`csc prec z` computes `csc z = 1 / sin z`.

### <a name="val-sinpi"></a>`sinPi`

```sml
val sinPi : int -> ComplexBall.t -> ComplexBall.t
```

`sinPi prec z` computes `sin (pi * z)` accurately at real integers and half-integers.

### <a name="val-cospi"></a>`cosPi`

```sml
val cosPi : int -> ComplexBall.t -> ComplexBall.t
```

`cosPi prec z` computes `cos (pi * z)` accurately at real integers and half-integers.

### <a name="val-sincospi"></a>`sinCosPi`

```sml
val sinCosPi : int -> ComplexBall.t -> ComplexBall.t * ComplexBall.t
```

`sinCosPi prec z` computes `(sin (pi * z), cos (pi * z))` simultaneously.

### <a name="val-tanpi"></a>`tanPi`

```sml
val tanPi : int -> ComplexBall.t -> ComplexBall.t
```

`tanPi prec z` computes `tan (pi * z)`.

### <a name="val-sinc"></a>`sinc`

```sml
val sinc : int -> ComplexBall.t -> ComplexBall.t
```

`sinc prec z` computes `sin z / z` (`1` at `0`).

### <a name="val-sincpi"></a>`sincPi`

```sml
val sincPi : int -> ComplexBall.t -> ComplexBall.t
```

`sincPi prec z` computes `sin (pi * z) / (pi * z)` (`1` at `0`).

## Complex inverse trigonometric functions

### <a name="val-asin"></a>`asin`

```sml
val asin : int -> ComplexBall.t -> ComplexBall.t
```

`asin prec z` computes principal complex `arcsin z` with cuts `(-inf, -1)` and `(1, +inf)`.

### <a name="val-acos"></a>`acos`

```sml
val acos : int -> ComplexBall.t -> ComplexBall.t
```

`acos prec z` computes principal complex `arccos z` with cuts `(-inf, -1)` and `(1, +inf)`.

### <a name="val-atan"></a>`atan`

```sml
val atan : int -> ComplexBall.t -> ComplexBall.t
```

`atan prec z` computes principal complex `arctan z` with cuts `(-i*inf, -i]` and `[i, +i*inf)`.

### <a name="val-acot"></a>`acot`

```sml
val acot : int -> ComplexBall.t -> ComplexBall.t
```

`acot prec z` computes principal complex `arccot z = atan (1 / z)`.

## Complex hyperbolic and inverse hyperbolic functions

### <a name="val-sinh"></a>`sinh`

```sml
val sinh : int -> ComplexBall.t -> ComplexBall.t
```

`sinh prec z` computes the complex hyperbolic sine of `z`.

### <a name="val-cosh"></a>`cosh`

```sml
val cosh : int -> ComplexBall.t -> ComplexBall.t
```

`cosh prec z` computes the complex hyperbolic cosine of `z`.

### <a name="val-sinhcosh"></a>`sinhCosh`

```sml
val sinhCosh : int -> ComplexBall.t -> ComplexBall.t * ComplexBall.t
```

`sinhCosh prec z` computes `(sinh z, cosh z)` simultaneously.

### <a name="val-tanh"></a>`tanh`

```sml
val tanh : int -> ComplexBall.t -> ComplexBall.t
```

`tanh prec z` computes the complex hyperbolic tangent without overflow at large `|Re z|`.

### <a name="val-coth"></a>`coth`

```sml
val coth : int -> ComplexBall.t -> ComplexBall.t
```

`coth prec z` computes `coth z = cosh z / sinh z`.

### <a name="val-asinh"></a>`asinh`

```sml
val asinh : int -> ComplexBall.t -> ComplexBall.t
```

`asinh prec z` computes principal complex `arsinh z` with cuts `(-i*inf, -i)` and `(i, +i*inf)`.

### <a name="val-acosh"></a>`acosh`

```sml
val acosh : int -> ComplexBall.t -> ComplexBall.t
```

`acosh prec z` computes principal complex `arcosh z` with cut `(-inf, 1)`.

### <a name="val-atanh"></a>`atanh`

```sml
val atanh : int -> ComplexBall.t -> ComplexBall.t
```

`atanh prec z` computes principal complex `artanh z` with cuts `(-inf, -1]` and `[1, +inf)`.

---

<sub>Generated by runedoc from lib/math/realinf/complex\_elem\_sig.sml; do not edit.</sub>
