# signature UNIT_SCALAR

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **UNIT_SCALAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | none |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/units/unit\_scalar\_sig.sml](../../../../lib/units/unit_scalar_sig.sml) |

## Synopsis

```sml
signature UNIT_SCALAR
```

Scalar numeric domain contract for functorized physical quantities.

Supports IEEE-754 [`real`](../../basis/sig/REAL.md#val-fromint), exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t), and caller-defined numeric
rings or fields via [`QuantityFn`](../fun/QuantityFn.md).

## Interface

<pre>
signature UNIT_SCALAR =
sig
  type <a href="#type-t">t</a>
  val <a href="#val-zero">zero</a> : t
  val <a href="#val-one">one</a> : t
  val <a href="#val-fromint">fromInt</a> : int -&gt; t
  val <a href="#val-fromreal">fromReal</a> : real -&gt; t
  val <a href="#val-fromrationalopt">fromRationalOpt</a> : Rational.t -&gt; t option
  val <a href="#val-toreal">toReal</a> : t -&gt; real
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-sub">sub</a> : t * t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-divop">divOp</a> : t * t -&gt; t
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-abs">abs</a> : t -&gt; t
  val <a href="#val-powint">powInt</a> : t * int -&gt; t
  val <a href="#val-powrealopt">powRealOpt</a> : t * real -&gt; t option
  val <a href="#val-sqrtopt">sqrtOpt</a> : t -&gt; t option
  val <a href="#val-cbrtopt">cbrtOpt</a> : t -&gt; t option
  val <a href="#val-sinopt">sinOpt</a> : t -&gt; t option
  val <a href="#val-cosopt">cosOpt</a> : t -&gt; t option
  val <a href="#val-tanopt">tanOpt</a> : t -&gt; t option
  val <a href="#val-asinopt">asinOpt</a> : t -&gt; t option
  val <a href="#val-acosopt">acosOpt</a> : t -&gt; t option
  val <a href="#val-atanopt">atanOpt</a> : t -&gt; t option
  val <a href="#val-atan2opt">atan2Opt</a> : t * t -&gt; t option
  val <a href="#val-expopt">expOpt</a> : t -&gt; t option
  val <a href="#val-lnopt">lnOpt</a> : t -&gt; t option
  val <a href="#val-log10opt">log10Opt</a> : t -&gt; t option
  val <a href="#val-compare">compare</a> : t * t -&gt; order
  val <a href="#val-isfinite">isFinite</a> : t -&gt; bool
  val <a href="#val-tostring">toString</a> : t -&gt; string
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Underlying numeric scalar type.

### <a name="val-zero"></a>`zero`

```sml
val zero : t
```

Additive identity `0`.

### <a name="val-one"></a>`one`

```sml
val one : t
```

Multiplicative identity `1`.

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : int -> t
```

`fromInt n` embeds integer `n` into [`t`](#type-t).

### <a name="val-fromreal"></a>`fromReal`

```sml
val fromReal : real -> t
```

`fromReal x` converts IEEE-754 [`real`](../../basis/sig/REAL.md#val-fromint) `x` into [`t`](#type-t).

### <a name="val-fromrationalopt"></a>`fromRationalOpt`

```sml
val fromRationalOpt : Rational.t -> t option
```

`fromRationalOpt q` embeds exact rational `q` into [`t`](#type-t), returning `NONE` if not representable.

### <a name="val-toreal"></a>`toReal`

```sml
val toReal : t -> real
```

`toReal x` projects `x` to IEEE-754 binary64 [`real`](../../basis/sig/REAL.md#val-fromint).

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (a, b)` returns `a + b`.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * t -> t
```

`sub (a, b)` returns `a - b`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (a, b)` returns `a * b`.

### <a name="val-divop"></a>`divOp`

```sml
val divOp : t * t -> t
```

`divOp (a, b)` returns `a / b`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t -> t
```

`neg x` returns `-x`.

### <a name="val-abs"></a>`abs`

```sml
val abs : t -> t
```

`abs x` returns `|x|`.

### <a name="val-powint"></a>`powInt`

```sml
val powInt : t * int -> t
```

`powInt (x, n)` computes `x^n` for integer `n`.

### <a name="val-powrealopt"></a>`powRealOpt`

```sml
val powRealOpt : t * real -> t option
```

`powRealOpt (x, p)` computes `x^p` for real exponent `p`, returning `NONE` if unsupported or out of domain.

### <a name="val-sqrtopt"></a>`sqrtOpt`

```sml
val sqrtOpt : t -> t option
```

`sqrtOpt x` computes `sqrt(x)`, returning `NONE` if exact square root is unavailable or `x < 0`.

### <a name="val-cbrtopt"></a>`cbrtOpt`

```sml
val cbrtOpt : t -> t option
```

`cbrtOpt x` computes the real cube root of `x`, returning `NONE` if unavailable.

### <a name="val-sinopt"></a>`sinOpt`

```sml
val sinOpt : t -> t option
```

`sinOpt x` computes `sin(x)` in radians, returning `NONE` if unsupported on exact domains.

### <a name="val-cosopt"></a>`cosOpt`

```sml
val cosOpt : t -> t option
```

`cosOpt x` computes `cos(x)` in radians, returning `NONE` if unsupported on exact domains.

### <a name="val-tanopt"></a>`tanOpt`

```sml
val tanOpt : t -> t option
```

`tanOpt x` computes `tan(x)` in radians, returning `NONE` if unsupported on exact domains.

### <a name="val-asinopt"></a>`asinOpt`

```sml
val asinOpt : t -> t option
```

`asinOpt x` computes `asin(x)` in radians, returning `NONE` if unsupported or out of `[-1, 1]`.

### <a name="val-acosopt"></a>`acosOpt`

```sml
val acosOpt : t -> t option
```

`acosOpt x` computes `acos(x)` in radians, returning `NONE` if unsupported or out of `[-1, 1]`.

### <a name="val-atanopt"></a>`atanOpt`

```sml
val atanOpt : t -> t option
```

`atanOpt x` computes `atan(x)` in radians, returning `NONE` if unsupported.

### <a name="val-atan2opt"></a>`atan2Opt`

```sml
val atan2Opt : t * t -> t option
```

`atan2Opt (y, x)` computes `atan2(y, x)` in radians, returning `NONE` if unsupported.

### <a name="val-expopt"></a>`expOpt`

```sml
val expOpt : t -> t option
```

`expOpt x` computes `exp(x)`, returning `NONE` if unsupported.

### <a name="val-lnopt"></a>`lnOpt`

```sml
val lnOpt : t -> t option
```

`lnOpt x` computes `ln(x)`, returning `NONE` if unsupported or `x <= 0`.

### <a name="val-log10opt"></a>`log10Opt`

```sml
val log10Opt : t -> t option
```

`log10Opt x` computes `log10(x)`, returning `NONE` if unsupported or `x <= 0`.

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (a, b)` orders `a` and `b`.

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : t -> bool
```

`isFinite x` returns `true` iff `x` is finite (not `NaN` or infinity).

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString x` renders `x` in canonical ASCII notation.

---

<sub>Generated by runedoc from lib/units/unit\_scalar\_sig.sml; do not edit.</sub>
