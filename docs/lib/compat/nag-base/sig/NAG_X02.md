# signature NAG_X02

[NAG Compatibility: Base Utilities](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_X02**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/base/nag\_x02\_sig.sml](../../../../../lib/compat/nag/base/nag_x02_sig.sml) |

## Synopsis

```sml
signature NAG_X02
structure NagX02 :> NAG_X02
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagX02`](../str/NagX02.md) | NAG Mark 31.1 Chapter X02 IEEE-754 machine constants compatibility facade. | [lib/compat/nag/base/nag\_x02.sml](../../../../../lib/compat/nag/base/nag_x02.sml) |

NAG Mark 31.1 Chapter `X02` IEEE-754 machine constants compatibility facade.

Shallow delegation over [`FloatConst`](../../../math/float/str/FloatConst.md) exposing canonical NAG `X02` short
names and descriptive long-name aliases.

**Equivalents** NAG Mark 31.1 `X02` ([`x02aj`](#val-x02aj), [`x02ak`](#val-x02ak), [`x02al`](#val-x02al), [`x02am`](#val-x02am),
[`x02be`](#val-x02be), [`x02bh`](#val-x02bh), [`x02bj`](#val-x02bj), [`x02bk`](#val-x02bk), [`x02bl`](#val-x02bl), [`x02da`](#val-x02da), [`x02dj`](#val-x02dj));
[`FloatConst`](../../../math/float/str/FloatConst.md); NumPy `np.finfo(np.float64)`.

## Contents

[Canonical short names](#canonical-short-names) &middot;
[Descriptive long-name aliases](#descriptive-long-name-aliases)

## Interface

<pre>
signature NAG_X02 =
sig
  val <a href="#val-x02aj">x02aj</a> : real
  val <a href="#val-x02ak">x02ak</a> : real
  val <a href="#val-x02al">x02al</a> : real
  val <a href="#val-x02am">x02am</a> : real
  val <a href="#val-x02be">x02be</a> : int
  val <a href="#val-x02bh">x02bh</a> : int
  val <a href="#val-x02bj">x02bj</a> : int
  val <a href="#val-x02bk">x02bk</a> : int
  val <a href="#val-x02bl">x02bl</a> : int
  val <a href="#val-x02da">x02da</a> : bool
  val <a href="#val-x02dj">x02dj</a> : bool
  val <a href="#val-nag_machine_precision">nag_machine_precision</a> : real
  val <a href="#val-nag_real_smallest_positive">nag_real_smallest_positive</a> : real
  val <a href="#val-nag_real_largest_number">nag_real_largest_number</a> : real
  val <a href="#val-nag_real_safe_small_number">nag_real_safe_small_number</a> : real
  val <a href="#val-nag_machine_decimal_digits">nag_machine_decimal_digits</a> : int
  val <a href="#val-nag_machine_radix">nag_machine_radix</a> : int
  val <a href="#val-nag_machine_digits">nag_machine_digits</a> : int
  val <a href="#val-nag_real_min_exp">nag_real_min_exp</a> : int
  val <a href="#val-nag_real_max_exp">nag_real_max_exp</a> : int
  val <a href="#val-nag_underflow_gradual">nag_underflow_gradual</a> : bool
  val <a href="#val-nag_machine_rounds">nag_machine_rounds</a> : bool
  val <a href="#val-nag_machine_eps">nag_machine_eps</a> : real
  val <a href="#val-nag_real_smallest_subnormal">nag_real_smallest_subnormal</a> : real
  val <a href="#val-nag_real_ulp">nag_real_ulp</a> : real -&gt; real
end
</pre>

## Canonical short names

### <a name="val-x02aj"></a>`x02aj`

```sml
val x02aj : real
```

Machine precision unit roundoff `2^~53` ([`FloatConst.unitRoundoff`](../../../math/float/sig/FLOAT_CONST.md#val-unitroundoff)).

**Equivalents** NAG [`x02aj`](#val-x02aj) ([`nag_machine_precision`](#val-nag_machine_precision)); [`FloatConst.unitRoundoff`](../../../math/float/sig/FLOAT_CONST.md#val-unitroundoff).

### <a name="val-x02ak"></a>`x02ak`

```sml
val x02ak : real
```

Smallest positive normal IEEE-754 binary64 number ([`FloatConst.minNormalPos`](../../../math/float/sig/FLOAT_CONST.md#val-minnormalpos)).

**Equivalents** NAG [`x02ak`](#val-x02ak) ([`nag_real_smallest_positive`](#val-nag_real_smallest_positive)); [`FloatConst.minNormalPos`](../../../math/float/sig/FLOAT_CONST.md#val-minnormalpos).

### <a name="val-x02al"></a>`x02al`

```sml
val x02al : real
```

Largest finite IEEE-754 binary64 number ([`FloatConst.maxFinite`](../../../math/float/sig/FLOAT_CONST.md#val-maxfinite)).

**Equivalents** NAG [`x02al`](#val-x02al) ([`nag_real_largest_number`](#val-nag_real_largest_number)); [`FloatConst.maxFinite`](../../../math/float/sig/FLOAT_CONST.md#val-maxfinite).

### <a name="val-x02am"></a>`x02am`

```sml
val x02am : real
```

Safe positive small threshold whose reciprocal does not overflow ([`FloatConst.safeMin`](../../../math/float/sig/FLOAT_CONST.md#val-safemin)).

**Equivalents** NAG [`x02am`](#val-x02am) ([`nag_real_safe_small_number`](#val-nag_real_safe_small_number)); [`FloatConst.safeMin`](../../../math/float/sig/FLOAT_CONST.md#val-safemin).

### <a name="val-x02be"></a>`x02be`

```sml
val x02be : int
```

Maximum number of significant decimal digits ([`FloatConst.decimalDigits`](../../../math/float/sig/FLOAT_CONST.md#val-decimaldigits)).

**Equivalents** NAG [`x02be`](#val-x02be) ([`nag_machine_decimal_digits`](#val-nag_machine_decimal_digits)); [`FloatConst.decimalDigits`](../../../math/float/sig/FLOAT_CONST.md#val-decimaldigits).

### <a name="val-x02bh"></a>`x02bh`

```sml
val x02bh : int
```

Floating-point radix base `2` ([`FloatConst.radix`](../../../math/float/sig/FLOAT_CONST.md#val-radix)).

**Equivalents** NAG [`x02bh`](#val-x02bh) ([`nag_machine_radix`](#val-nag_machine_radix)); [`FloatConst.radix`](../../../math/float/sig/FLOAT_CONST.md#val-radix).

### <a name="val-x02bj"></a>`x02bj`

```sml
val x02bj : int
```

Number of binary significand precision bits `53` ([`FloatConst.digits`](../../../math/float/sig/FLOAT_CONST.md#val-digits)).

**Equivalents** NAG [`x02bj`](#val-x02bj) ([`nag_machine_digits`](#val-nag_machine_digits)); [`FloatConst.digits`](../../../math/float/sig/FLOAT_CONST.md#val-digits).

### <a name="val-x02bk"></a>`x02bk`

```sml
val x02bk : int
```

Minimum unbiased normal exponent `~1021` ([`FloatConst.minExp`](../../../math/float/sig/FLOAT_CONST.md#val-minexp)).

**Equivalents** NAG [`x02bk`](#val-x02bk) ([`nag_real_min_exp`](#val-nag_real_min_exp)); [`FloatConst.minExp`](../../../math/float/sig/FLOAT_CONST.md#val-minexp).

### <a name="val-x02bl"></a>`x02bl`

```sml
val x02bl : int
```

Maximum unbiased normal exponent `1024` ([`FloatConst.maxExp`](../../../math/float/sig/FLOAT_CONST.md#val-maxexp)).

**Equivalents** NAG [`x02bl`](#val-x02bl) ([`nag_real_max_exp`](#val-nag_real_max_exp)); [`FloatConst.maxExp`](../../../math/float/sig/FLOAT_CONST.md#val-maxexp).

### <a name="val-x02da"></a>`x02da`

```sml
val x02da : bool
```

`true` when IEEE-754 gradual underflow (subnormals) is supported ([`FloatConst.hasSubnormals`](../../../math/float/sig/FLOAT_CONST.md#val-hassubnormals)).

**Equivalents** NAG [`x02da`](#val-x02da) ([`nag_underflow_gradual`](#val-nag_underflow_gradual)); [`FloatConst.hasSubnormals`](../../../math/float/sig/FLOAT_CONST.md#val-hassubnormals).

### <a name="val-x02dj"></a>`x02dj`

```sml
val x02dj : bool
```

`true` when arithmetic rounds to nearest even ([`FloatConst.roundsToNearest`](../../../math/float/sig/FLOAT_CONST.md#val-roundstonearest)).

**Equivalents** NAG [`x02dj`](#val-x02dj) ([`nag_machine_rounds`](#val-nag_machine_rounds)); [`FloatConst.roundsToNearest`](../../../math/float/sig/FLOAT_CONST.md#val-roundstonearest).

## Descriptive long-name aliases

### <a name="val-nag_machine_precision"></a>`nag_machine_precision`

```sml
val nag_machine_precision : real
```

Machine precision unit roundoff `2^~53` ([`x02aj`](#val-x02aj)).

**Equivalents** NAG [`x02aj`](#val-x02aj) ([`nag_machine_precision`](#val-nag_machine_precision)).

### <a name="val-nag_real_smallest_positive"></a>`nag_real_smallest_positive`

```sml
val nag_real_smallest_positive : real
```

Smallest positive normal number ([`x02ak`](#val-x02ak)).

**Equivalents** NAG [`x02ak`](#val-x02ak) ([`nag_real_smallest_positive`](#val-nag_real_smallest_positive)).

### <a name="val-nag_real_largest_number"></a>`nag_real_largest_number`

```sml
val nag_real_largest_number : real
```

Largest finite representable number ([`x02al`](#val-x02al)).

**Equivalents** NAG [`x02al`](#val-x02al) ([`nag_real_largest_number`](#val-nag_real_largest_number)).

### <a name="val-nag_real_safe_small_number"></a>`nag_real_safe_small_number`

```sml
val nag_real_safe_small_number : real
```

Safe positive small number whose reciprocal does not overflow ([`x02am`](#val-x02am)).

**Equivalents** NAG [`x02am`](#val-x02am) ([`nag_real_safe_small_number`](#val-nag_real_safe_small_number)).

### <a name="val-nag_machine_decimal_digits"></a>`nag_machine_decimal_digits`

```sml
val nag_machine_decimal_digits : int
```

Number of base-10 precision digits ([`x02be`](#val-x02be)).

**Equivalents** NAG [`x02be`](#val-x02be) ([`nag_machine_decimal_digits`](#val-nag_machine_decimal_digits)).

### <a name="val-nag_machine_radix"></a>`nag_machine_radix`

```sml
val nag_machine_radix : int
```

Floating-point radix ([`x02bh`](#val-x02bh)).

**Equivalents** NAG [`x02bh`](#val-x02bh) ([`nag_machine_radix`](#val-nag_machine_radix)).

### <a name="val-nag_machine_digits"></a>`nag_machine_digits`

```sml
val nag_machine_digits : int
```

Number of binary significand bits ([`x02bj`](#val-x02bj)).

**Equivalents** NAG [`x02bj`](#val-x02bj) ([`nag_machine_digits`](#val-nag_machine_digits)).

### <a name="val-nag_real_min_exp"></a>`nag_real_min_exp`

```sml
val nag_real_min_exp : int
```

Minimum unbiased normal exponent ([`x02bk`](#val-x02bk)).

**Equivalents** NAG [`x02bk`](#val-x02bk) ([`nag_real_min_exp`](#val-nag_real_min_exp)).

### <a name="val-nag_real_max_exp"></a>`nag_real_max_exp`

```sml
val nag_real_max_exp : int
```

Maximum unbiased normal exponent ([`x02bl`](#val-x02bl)).

**Equivalents** NAG [`x02bl`](#val-x02bl) ([`nag_real_max_exp`](#val-nag_real_max_exp)).

### <a name="val-nag_underflow_gradual"></a>`nag_underflow_gradual`

```sml
val nag_underflow_gradual : bool
```

`true` when gradual underflow is supported ([`x02da`](#val-x02da)).

**Equivalents** NAG [`x02da`](#val-x02da) ([`nag_underflow_gradual`](#val-nag_underflow_gradual)).

### <a name="val-nag_machine_rounds"></a>`nag_machine_rounds`

```sml
val nag_machine_rounds : bool
```

`true` when arithmetic rounds to nearest ([`x02dj`](#val-x02dj)).

**Equivalents** NAG [`x02dj`](#val-x02dj) ([`nag_machine_rounds`](#val-nag_machine_rounds)).

### <a name="val-nag_machine_eps"></a>`nag_machine_eps`

```sml
val nag_machine_eps : real
```

Machine epsilon `2^~52` ([`FloatConst.machineEps`](../../../math/float/sig/FLOAT_CONST.md#val-machineeps), twice [`x02aj`](#val-x02aj)).

**Equivalents** NumPy `finfo.eps`; [`FloatConst.machineEps`](../../../math/float/sig/FLOAT_CONST.md#val-machineeps).

### <a name="val-nag_real_smallest_subnormal"></a>`nag_real_smallest_subnormal`

```sml
val nag_real_smallest_subnormal : real
```

Smallest positive subnormal number ([`FloatConst.minSubnormalPos`](../../../math/float/sig/FLOAT_CONST.md#val-minsubnormalpos)).

**Equivalents** [`FloatConst.minSubnormalPos`](../../../math/float/sig/FLOAT_CONST.md#val-minsubnormalpos).

### <a name="val-nag_real_ulp"></a>`nag_real_ulp`

```sml
val nag_real_ulp : real -> real
```

`nag_real_ulp x` returns the unit in the last place at finite `x`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `x` is non-finite.

**Equivalents** [`FloatConst.ulp`](../../../math/float/sig/FLOAT_CONST.md#val-ulp).

---

<sub>Generated by runedoc from lib/compat/nag/base/nag\_x02\_sig.sml; do not edit.</sub>
