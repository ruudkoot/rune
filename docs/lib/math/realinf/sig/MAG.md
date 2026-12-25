# signature MAG

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MAG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/mag\_sig.sml](../../../../../lib/math/realinf/mag_sig.sml) |

## Synopsis

```sml
signature MAG
structure Mag :> MAG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Mag`](../str/Mag.md) |  | [lib/math/realinf/mag.sml](../../../../../lib/math/realinf/mag.sml) |

Fast unsigned error-radius bounds with 30-bit significand and unbounded
exponent, modeled on Arb `mag_t`.

Upper-bound operations round strictly upward in O(1) time; `*Lower` helpers
round strictly downward for denominator bounds and separation checks.

**Equivalents** FLINT `mag_t`.

## Contents

[Types](#types) &middot;
[Constants and constructors](#constants-and-constructors) &middot;
[Inspection and ordering](#inspection-and-ordering) &middot;
[Arithmetic](#arithmetic) &middot;
[Transcendental error bounds](#transcendental-error-bounds) &middot;
[Formatting](#formatting)

## Interface

<pre>
signature MAG =
sig
  type <a href="#type-t">t</a>
  val <a href="#val-zero">zero</a> : t
  val <a href="#val-one">one</a> : t
  val <a href="#val-posinf">posInf</a> : t
  val <a href="#val-fromint">fromInt</a> : int -&gt; t
  val <a href="#val-fromintinf">fromIntInf</a> : IntInf.int -&gt; t
  val <a href="#val-fromintinflower">fromIntInfLower</a> : IntInf.int -&gt; t
  val <a href="#val-from2exp">from2Exp</a> : IntInf.int -&gt; t
  val <a href="#val-fromreal">fromReal</a> : real -&gt; t
  val <a href="#val-iszero">isZero</a> : t -&gt; bool
  val <a href="#val-isfinite">isFinite</a> : t -&gt; bool
  val <a href="#val-isinf">isInf</a> : t -&gt; bool
  val <a href="#val-tomanexp">toManExp</a> : t -&gt; {<a href="#fld-tomanexp.man">man</a> : int, <a href="#fld-tomanexp.exp">exp</a> : IntInf.int} option
  val <a href="#val-toreal">toReal</a> : t -&gt; real
  val <a href="#val-compare">compare</a> : t * t -&gt; order
  val <a href="#val-min">min</a> : t * t -&gt; t
  val <a href="#val-max">max</a> : t * t -&gt; t
  val <a href="#val-mul2exp">mul2Exp</a> : t * IntInf.int -&gt; t
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-add2exp">add2Exp</a> : t * IntInf.int -&gt; t
  val <a href="#val-sublower">subLower</a> : t * t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-mullower">mulLower</a> : t * t -&gt; t
  val <a href="#val-divide">divide</a> : t * t -&gt; t
  val <a href="#val-dividelower">divideLower</a> : t * t -&gt; t
  val <a href="#val-inv">inv</a> : t -&gt; t
  val <a href="#val-invlower">invLower</a> : t -&gt; t
  val <a href="#val-sqr">sqr</a> : t -&gt; t
  val <a href="#val-sqrt">sqrt</a> : t -&gt; t
  val <a href="#val-sqrtlower">sqrtLower</a> : t -&gt; t
  val <a href="#val-rsqrt">rsqrt</a> : t -&gt; t
  val <a href="#val-pow">pow</a> : t * int -&gt; t
  val <a href="#val-exp">exp</a> : t -&gt; t
  val <a href="#val-expm1">expm1</a> : t -&gt; t
  val <a href="#val-expneg">expNeg</a> : t -&gt; t
  val <a href="#val-log1p">log1p</a> : t -&gt; t
  val <a href="#val-geomseries">geomSeries</a> : t * int -&gt; t
  val <a href="#val-tostring">toString</a> : t -&gt; string
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Unsigned non-negative error bound: zero, finite `m * 2^(e - 30)`, or `+inf`.

## Constants and constructors

### <a name="val-zero"></a>`zero`

```sml
val zero : t
```

Exact zero radius (`0`).

### <a name="val-one"></a>`one`

```sml
val one : t
```

Exact unit radius (`1`).

### <a name="val-posinf"></a>`posInf`

```sml
val posInf : t
```

Positive infinity bound (`+inf`), representing an unbounded error radius.

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : int -> t
```

`fromInt n` returns an exact upper bound for `|n|`.

**Example** `isZero (fromInt 0) andalso not (isZero (fromInt 5))`

### <a name="val-fromintinf"></a>`fromIntInf`

```sml
val fromIntInf : IntInf.int -> t
```

`fromIntInf n` returns a tight upper bound for `|n|`.

### <a name="val-fromintinflower"></a>`fromIntInfLower`

```sml
val fromIntInfLower : IntInf.int -> t
```

`fromIntInfLower n` returns a tight lower bound for `|n|`.

### <a name="val-from2exp"></a>`from2Exp`

```sml
val from2Exp : IntInf.int -> t
```

`from2Exp e` returns the exact radius `2^e`.

### <a name="val-fromreal"></a>`fromReal`

```sml
val fromReal : real -> t
```

`fromReal x` returns an upper bound for `|x|`, or [`posInf`](#val-posinf) for non-finite `x`.

## Inspection and ordering

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : t -> bool
```

`isZero r` returns `true` iff `r` is exact zero.

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : t -> bool
```

`isFinite r` returns `true` iff `r` is not [`posInf`](#val-posinf).

### <a name="val-isinf"></a>`isInf`

```sml
val isInf : t -> bool
```

`isInf r` returns `true` iff `r` is [`posInf`](#val-posinf).

### <a name="val-tomanexp"></a>`toManExp`

```sml
val toManExp : t -> {man : int, exp : IntInf.int} option
```

`toManExp r` returns `SOME {man, exp}` with `2^29 <= man < 2^30` for positive finite `r`, else `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tomanexp.man"></a>`man` | `int` |  |
| <a name="fld-tomanexp.exp"></a>`exp` | `IntInf.int` |  |

### <a name="val-toreal"></a>`toReal`

```sml
val toReal : t -> real
```

`toReal r` converts `r` upward to IEEE-754 binary64, returning [`Real.posInf`](../../../basis/sig/REAL.md#val-posinf) on overflow.

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (a, b)` orders two bounds totally (`zero < finite < posInf`).

**Example** `compare (zero, one) = LESS`

### <a name="val-min"></a>`min`

```sml
val min : t * t -> t
```

`min (a, b)` returns the smaller of `a` and `b`.

### <a name="val-max"></a>`max`

```sml
val max : t * t -> t
```

`max (a, b)` returns the larger of `a` and `b`.

## Arithmetic

### <a name="val-mul2exp"></a>`mul2Exp`

```sml
val mul2Exp : t * IntInf.int -> t
```

`mul2Exp (r, e)` scales `r` exactly by `2^e`.

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (a, b)` returns an upper bound for `a + b`.

### <a name="val-add2exp"></a>`add2Exp`

```sml
val add2Exp : t * IntInf.int -> t
```

`add2Exp (r, e)` returns an upper bound for `r + 2^e`.

### <a name="val-sublower"></a>`subLower`

```sml
val subLower : t * t -> t
```

`subLower (a, b)` returns a non-negative lower bound for `max (0, a - b)`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (a, b)` returns an upper bound for `a * b` (`0 * inf = 0`).

### <a name="val-mullower"></a>`mulLower`

```sml
val mulLower : t * t -> t
```

`mulLower (a, b)` returns a lower bound for `a * b`.

### <a name="val-divide"></a>`divide`

```sml
val divide : t * t -> t
```

`divide (a, b)` returns an upper bound for `a / b`, or [`posInf`](#val-posinf) if `b` is zero.

### <a name="val-dividelower"></a>`divideLower`

```sml
val divideLower : t * t -> t
```

`divideLower (a, b)` returns a lower bound for `a / b`, or [`zero`](#val-zero) if `b` is infinite.

### <a name="val-inv"></a>`inv`

```sml
val inv : t -> t
```

`inv r` returns an upper bound for `1 / r`, or [`posInf`](#val-posinf) if `r` is zero.

### <a name="val-invlower"></a>`invLower`

```sml
val invLower : t -> t
```

`invLower r` returns a lower bound for `1 / r`, or [`zero`](#val-zero) if `r` is infinite.

### <a name="val-sqr"></a>`sqr`

```sml
val sqr : t -> t
```

`sqr r` returns an upper bound for `r^2`.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : t -> t
```

`sqrt r` returns an upper bound for `sqrt r`.

### <a name="val-sqrtlower"></a>`sqrtLower`

```sml
val sqrtLower : t -> t
```

`sqrtLower r` returns a lower bound for `sqrt r`.

### <a name="val-rsqrt"></a>`rsqrt`

```sml
val rsqrt : t -> t
```

`rsqrt r` returns an upper bound for `1 / sqrt r`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * int -> t
```

`pow (r, n)` returns an upper bound for `r^n` with `n >= 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

## Transcendental error bounds

### <a name="val-exp"></a>`exp`

```sml
val exp : t -> t
```

`exp r` returns an upper bound for `exp r`.

### <a name="val-expm1"></a>`expm1`

```sml
val expm1 : t -> t
```

`expm1 r` returns an upper bound for `exp r - 1` without cancellation near zero.

### <a name="val-expneg"></a>`expNeg`

```sml
val expNeg : t -> t
```

`expNeg r` returns an upper bound for `exp (~r)`.

### <a name="val-log1p"></a>`log1p`

```sml
val log1p : t -> t
```

`log1p r` returns an upper bound for `ln (1 + r)` without cancellation near zero.

### <a name="val-geomseries"></a>`geomSeries`

```sml
val geomSeries : t * int -> t
```

`geomSeries (c, n)` returns an upper bound for `sum_{k >= n} c^k`, or [`posInf`](#val-posinf) if `c >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

## Formatting

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString r` formats `r` in compact scientific notation (e.g. `"1.2e-20"`, `"0"`, `"inf"`).

---

<sub>Generated by runedoc from lib/math/realinf/mag\_sig.sml; do not edit.</sub>
