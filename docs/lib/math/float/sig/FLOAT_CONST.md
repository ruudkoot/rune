# signature FLOAT_CONST

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; **FLOAT_CONST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/math/float/float\_const\_sig.sml](../../../../../lib/math/float/float_const_sig.sml) |

## Synopsis

```sml
signature FLOAT_CONST
structure FloatConst :> FLOAT_CONST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FloatConst`](../str/FloatConst.md) |  | [lib/math/float/float\_const.sml](../../../../../lib/math/float/float_const.sml) |

Mathematical constants and IEEE-754 binary64 machine-precision inquiries.

Zero-tensor pure SML '97 constants for numerical algorithms in
`lib/math/float` and higher numerical libraries.

**Equivalents** NAG Mark 31.1 `X01` (`x01aa`, `x01ab`), `X02` (`x02aj`,
`x02ak`, `x02al`, `x02am`, `x02be`, `x02bh`, `x02bj`, `x02bk`, `x02bl`,
`x02da`, `x02dj`); C `<float.h>` / `<math.h>`; NumPy `np.finfo(np.float64)`.

## Contents

[Mathematical constants (\`X01\`)](#mathematical-constants-x01) &middot;
[IEEE-754 binary64 machine constants (\`X02\`)](#ieee-754-binary64-machine-constants-x02)

## Interface

<pre>
signature FLOAT_CONST =
sig
  val <a href="#val-pi">pi</a> : real
  val <a href="#val-twopi">twoPi</a> : real
  val <a href="#val-halfpi">halfPi</a> : real
  val <a href="#val-invpi">invPi</a> : real
  val <a href="#val-twooversqrtpi">twoOverSqrtPi</a> : real
  val <a href="#val-e">e</a> : real
  val <a href="#val-ln2">ln2</a> : real
  val <a href="#val-ln10">ln10</a> : real
  val <a href="#val-eulergamma">eulerGamma</a> : real
  val <a href="#val-catalan">catalan</a> : real
  val <a href="#val-sqrt2">sqrt2</a> : real
  val <a href="#val-sqrtpi">sqrtPi</a> : real
  val <a href="#val-sqrt2pi">sqrt2Pi</a> : real
  val <a href="#val-lnsqrt2pi">lnSqrt2Pi</a> : real
  val <a href="#val-goldenratio">goldenRatio</a> : real
  val <a href="#val-radix">radix</a> : int
  val <a href="#val-digits">digits</a> : int
  val <a href="#val-decimaldigits">decimalDigits</a> : int
  val <a href="#val-machineeps">machineEps</a> : real
  val <a href="#val-unitroundoff">unitRoundoff</a> : real
  val <a href="#val-minnormalpos">minNormalPos</a> : real
  val <a href="#val-minsubnormalpos">minSubnormalPos</a> : real
  val <a href="#val-safemin">safeMin</a> : real
  val <a href="#val-maxfinite">maxFinite</a> : real
  val <a href="#val-minexp">minExp</a> : int
  val <a href="#val-maxexp">maxExp</a> : int
  val <a href="#val-hassubnormals">hasSubnormals</a> : bool
  val <a href="#val-roundstonearest">roundsToNearest</a> : bool
  val <a href="#val-ulp">ulp</a> : real -&gt; real
end
</pre>

## Mathematical constants (\`X01\`)

### <a name="val-pi"></a>`pi`

```sml
val pi : real
```

Ratio of a circle's circumference to its diameter (`3.1415926535897932...`).

**Equivalents** NAG `x01aa` (`nag_pi`).

### <a name="val-twopi"></a>`twoPi`

```sml
val twoPi : real
```

Constant `2 * pi`.

### <a name="val-halfpi"></a>`halfPi`

```sml
val halfPi : real
```

Constant `pi / 2`.

### <a name="val-invpi"></a>`invPi`

```sml
val invPi : real
```

Constant `1 / pi`.

### <a name="val-twooversqrtpi"></a>`twoOverSqrtPi`

```sml
val twoOverSqrtPi : real
```

Constant `2 / sqrt(pi)`.

### <a name="val-e"></a>`e`

```sml
val e : real
```

Euler's number `e = exp(1)`.

### <a name="val-ln2"></a>`ln2`

```sml
val ln2 : real
```

Natural logarithm `ln 2`.

### <a name="val-ln10"></a>`ln10`

```sml
val ln10 : real
```

Natural logarithm `ln 10`.

### <a name="val-eulergamma"></a>`eulerGamma`

```sml
val eulerGamma : real
```

Euler-Mascheroni constant `gamma` (`0.5772156649015328...`).

**Equivalents** NAG `x01ab` (`nag_euler`).

### <a name="val-catalan"></a>`catalan`

```sml
val catalan : real
```

Catalan's constant `G` (`0.9159655941772190...`).

### <a name="val-sqrt2"></a>`sqrt2`

```sml
val sqrt2 : real
```

Square root `sqrt 2`.

### <a name="val-sqrtpi"></a>`sqrtPi`

```sml
val sqrtPi : real
```

Square root `sqrt pi`.

### <a name="val-sqrt2pi"></a>`sqrt2Pi`

```sml
val sqrt2Pi : real
```

Square root `sqrt(2 * pi)`.

### <a name="val-lnsqrt2pi"></a>`lnSqrt2Pi`

```sml
val lnSqrt2Pi : real
```

Natural logarithm `ln(sqrt(2 * pi))`.

### <a name="val-goldenratio"></a>`goldenRatio`

```sml
val goldenRatio : real
```

Golden ratio `(1 + sqrt 5) / 2`.

## IEEE-754 binary64 machine constants (\`X02\`)

### <a name="val-radix"></a>`radix`

```sml
val radix : int
```

Floating-point radix (`2`).

**Equivalents** NAG `x02bh` (`nag_machine_radix`).

### <a name="val-digits"></a>`digits`

```sml
val digits : int
```

Number of significand bits (`53`).

**Equivalents** NAG `x02bj` (`nag_machine_digits`).

### <a name="val-decimaldigits"></a>`decimalDigits`

```sml
val decimalDigits : int
```

Base-10 precision digits (`15`).

**Equivalents** NAG `x02be` (`nag_machine_decimal_digits`).

### <a name="val-machineeps"></a>`machineEps`

```sml
val machineEps : real
```

Machine epsilon `2^~52` (distance from `1.0` to the next representable [`real`](../../../basis/sig/REAL.md#val-fromint)).

**Equivalents** NAG `x02aj` (`nag_machine_precision`, scaled by 2); NumPy `finfo.eps`.

### <a name="val-unitroundoff"></a>`unitRoundoff`

```sml
val unitRoundoff : real
```

Unit roundoff `2^~53` (`0.5 * machineEps`, matching NAG `x02aj`).

**Equivalents** NAG `x02aj` (`nag_machine_precision`).

### <a name="val-minnormalpos"></a>`minNormalPos`

```sml
val minNormalPos : real
```

Smallest positive normal number (`2^~1022`).

**Equivalents** NAG `x02ak` (`nag_real_smallest_positive`).

### <a name="val-minsubnormalpos"></a>`minSubnormalPos`

```sml
val minSubnormalPos : real
```

Smallest positive subnormal number (`2^~1074`).

### <a name="val-safemin"></a>`safeMin`

```sml
val safeMin : real
```

Safe positive threshold [`safeMin`](#val-safemin) such that `1.0 / safeMin` does not overflow.

**Equivalents** NAG `x02am` (`nag_real_safe_small_number`); LAPACK `dlamch("S")`.

### <a name="val-maxfinite"></a>`maxFinite`

```sml
val maxFinite : real
```

Largest finite representable [`real`](../../../basis/sig/REAL.md#val-fromint).

**Equivalents** NAG `x02al` (`nag_real_largest_number`).

### <a name="val-minexp"></a>`minExp`

```sml
val minExp : int
```

Minimum unbiased normal exponent (`~1021` in LAPACK/NAG 1-based convention).

**Equivalents** NAG `x02bk` (`nag_real_min_exp`).

### <a name="val-maxexp"></a>`maxExp`

```sml
val maxExp : int
```

Maximum unbiased normal exponent (`1024` in LAPACK/NAG 1-based convention).

**Equivalents** NAG `x02bl` (`nag_real_max_exp`).

### <a name="val-hassubnormals"></a>`hasSubnormals`

```sml
val hasSubnormals : bool
```

`true` when IEEE-754 gradual underflow (subnormals) is supported.

**Equivalents** NAG `x02da` (`nag_underflow_gradual`).

### <a name="val-roundstonearest"></a>`roundsToNearest`

```sml
val roundsToNearest : bool
```

`true` when arithmetic rounds to nearest even by default.

**Equivalents** NAG `x02dj` (`nag_machine_rounds`).

### <a name="val-ulp"></a>`ulp`

```sml
val ulp : real -> real
```

`ulp x` returns the unit in the last place at finite `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `x` is non-finite.

---

<sub>Generated by runedoc from lib/math/float/float\_const\_sig.sml; do not edit.</sub>
