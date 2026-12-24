# signature UNIT

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **UNIT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 56 of 56 entries documented |
| Tests | not listed |
| Source | [lib/units/unit\_sig.sml](../../../../lib/units/unit_sig.sml) |

## Synopsis

```sml
signature UNIT
structure Unit :> UNIT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Unit`](../str/Unit.md) | Physical unit values with exact symbolic `(Rational.t * pi^p)` and empirical conversion factors, SI/IEC prefixes, compound unit terms, affine offset scales, logarithmic scales, and UCUM special non-linear scale transforms. | [lib/units/unit.sml](../../../../lib/units/unit.sml) |

Physical unit values with exact symbolic `(Rational.t * pi^p)` and empirical
conversion factors, SI/IEC prefixes, compound unit terms, affine offset
scales, logarithmic scales, and UCUM special non-linear scale transforms.

## Contents

[Factor Algebra](#factor-algebra) &middot;
[Prefix Catalog](#prefix-catalog) &middot;
[Unit Constructors &amp; Modifiers](#unit-constructors--modifiers) &middot;
[Compound Unit Algebra](#compound-unit-algebra) &middot;
[Inspection &amp; Comparison](#inspection--comparison)

## Interface

<pre>
signature UNIT =
sig
  datatype <a href="#type-factor">factor</a> =
      <a href="#con-exactfactor">ExactFactor</a> of {
        <a href="#fld-exactfactor.rat">rat</a> : Rational.t,
        <a href="#fld-exactfactor.piexp">piExp</a> : Rational.t
      }
    | <a href="#con-measuredfactor">MeasuredFactor</a> of {
        <a href="#fld-measuredfactor.value">value</a> : real,
        <a href="#fld-measuredfactor.stdunc">stdUnc</a> : real
      }
  type <a href="#type-prefix">prefix</a> = {
    <a href="#fld-prefix.name">name</a> : string,
    <a href="#fld-prefix.symbol">symbol</a> : string,
    <a href="#fld-prefix.unicodesymbol">unicodeSymbol</a> : string,
    <a href="#fld-prefix.ucumcode">ucumCode</a> : string,
    <a href="#fld-prefix.base">base</a> : int,
    <a href="#fld-prefix.exponent">exponent</a> : int
  }
  datatype <a href="#type-scale">scale</a> =
      <a href="#con-scalelinear">ScaleLinear</a>
    | <a href="#con-scaleaffine">ScaleAffine</a> of {<a href="#fld-scaleaffine.offset">offset</a> : factor}
    | <a href="#con-scalelog">ScaleLog</a> of {<a href="#fld-scalelog.base">base</a> : real, <a href="#fld-scalelog.reffactor">refFactor</a> : factor, <a href="#fld-scalelog.multiplier">multiplier</a> : real}
    | <a href="#con-scalespecial">ScaleSpecial</a> of {
        <a href="#fld-scalespecial.id">id</a> : string,
        <a href="#fld-scalespecial.name">name</a> : string,
        <a href="#fld-scalespecial.tolinear">toLinear</a> : real -&gt; real,
        <a href="#fld-scalespecial.fromlinear">fromLinear</a> : real -&gt; real
      }
  type <a href="#type-term">term</a> = {
    <a href="#fld-term.symbol">symbol</a> : string,
    <a href="#fld-term.prefix">prefix</a> : prefix option,
    <a href="#fld-term.exp">exp</a> : Rational.t
  }
  type <a href="#type-t">t</a>
  val <a href="#val-factorone">factorOne</a> : factor
  val <a href="#val-factorfromint">factorFromInt</a> : int -&gt; factor
  val <a href="#val-factorfromrational">factorFromRational</a> : Rational.t -&gt; factor
  val <a href="#val-factorfrompi">factorFromPi</a> : Rational.t * Rational.t -&gt; factor
  val <a href="#val-factormeasured">factorMeasured</a> : real * real -&gt; factor
  val <a href="#val-factormul">factorMul</a> : factor * factor -&gt; factor
  val <a href="#val-factordiv">factorDiv</a> : factor * factor -&gt; factor
  val <a href="#val-factorinv">factorInv</a> : factor -&gt; factor
  val <a href="#val-factorpow">factorPow</a> : factor * int -&gt; factor
  val <a href="#val-factorpowrat">factorPowRat</a> : factor * Rational.t -&gt; factor
  val <a href="#val-factortoreal">factorToReal</a> : factor -&gt; real
  val <a href="#val-factortorationalopt">factorToRationalOpt</a> : factor -&gt; Rational.t option
  val <a href="#val-factorstdunc">factorStdUnc</a> : factor -&gt; real
  val <a href="#val-factorisexact">factorIsExact</a> : factor -&gt; bool
  val <a href="#val-siprefixes">siPrefixes</a> : prefix list
  val <a href="#val-iecprefixes">iecPrefixes</a> : prefix list
  val <a href="#val-prefixfactor">prefixFactor</a> : prefix -&gt; Rational.t
  val <a href="#val-lookupprefix">lookupPrefix</a> : string -&gt; prefix option
  val <a href="#val-dimensionless">dimensionless</a> : t
  val <a href="#val-baseunit">baseUnit</a> : {<a href="#fld-baseunit.name">name</a> : string, <a href="#fld-baseunit.symbol">symbol</a> : string, <a href="#fld-baseunit.dim">dim</a> : Dimension.t} -&gt; t
  val <a href="#val-derived">derived</a> : {<a href="#fld-derived.name">name</a> : string, <a href="#fld-derived.symbol">symbol</a> : string, <a href="#fld-derived.factor">factor</a> : factor, <a href="#fld-derived.dim">dim</a> : Dimension.t} -&gt; t
  val <a href="#val-withprefix">withPrefix</a> : prefix * t -&gt; t
  val <a href="#val-withaffine">withAffine</a> : {<a href="#fld-withaffine.name">name</a> : string, <a href="#fld-withaffine.symbol">symbol</a> : string, <a href="#fld-withaffine.factor">factor</a> : factor, <a href="#fld-withaffine.offset">offset</a> : factor, <a href="#fld-withaffine.dim">dim</a> : Dimension.t} -&gt; t
  val <a href="#val-withlog">withLog</a> : {
    <a href="#fld-withlog.name">name</a> : string,
    <a href="#fld-withlog.symbol">symbol</a> : string,
    <a href="#fld-withlog.base">base</a> : real,
    <a href="#fld-withlog.reffactor">refFactor</a> : factor,
    <a href="#fld-withlog.multiplier">multiplier</a> : real,
    <a href="#fld-withlog.dim">dim</a> : Dimension.t
  } -&gt; t
  val <a href="#val-withspecial">withSpecial</a> : {
    <a href="#fld-withspecial.name">name</a> : string,
    <a href="#fld-withspecial.symbol">symbol</a> : string,
    <a href="#fld-withspecial.id">id</a> : string,
    <a href="#fld-withspecial.dim">dim</a> : Dimension.t,
    <a href="#fld-withspecial.tolinear">toLinear</a> : real -&gt; real,
    <a href="#fld-withspecial.fromlinear">fromLinear</a> : real -&gt; real
  } -&gt; t
  val <a href="#val-withkind">withKind</a> : Dimension.quantity_kind * t -&gt; t
  val <a href="#val-stripkind">stripKind</a> : t -&gt; t
  val <a href="#val-deltaof">deltaOf</a> : t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-divop">divOp</a> : t * t -&gt; t
  val <a href="#val-inv">inv</a> : t -&gt; t
  val <a href="#val-pow">pow</a> : t * int -&gt; t
  val <a href="#val-powrat">powRat</a> : t * Rational.t -&gt; t
  val <a href="#val-powratwith">powRatWith</a> : UnitLimits.t -&gt; t * Rational.t -&gt; t
  val <a href="#val-name">name</a> : t -&gt; string
  val <a href="#val-symbol">symbol</a> : t -&gt; string
  val <a href="#val-dimension">dimension</a> : t -&gt; Dimension.t
  val <a href="#val-kind">kind</a> : t -&gt; Dimension.quantity_kind
  val <a href="#val-factor">factor</a> : t -&gt; factor
  val <a href="#val-scale">scale</a> : t -&gt; scale
  val <a href="#val-terms">terms</a> : t -&gt; term list
  val <a href="#val-islinear">isLinear</a> : t -&gt; bool
  val <a href="#val-isaffine">isAffine</a> : t -&gt; bool
  val <a href="#val-islog">isLog</a> : t -&gt; bool
  val <a href="#val-isspecial">isSpecial</a> : t -&gt; bool
  val <a href="#val-isdimensionless">isDimensionless</a> : t -&gt; bool
  val <a href="#val-iscompatible">isCompatible</a> : t * t -&gt; bool
  val <a href="#val-iscompatiblewith">isCompatibleWith</a> : Dimension.kind_policy -&gt; t * t -&gt; bool
  val <a href="#val-sameunit">sameUnit</a> : t * t -&gt; bool
  val <a href="#val-samemagnitude">sameMagnitude</a> : t * t -&gt; bool
  val <a href="#val-compare">compare</a> : t * t -&gt; order
end
</pre>

### <a name="type-factor"></a>`factor`

```sml
datatype factor =
    ExactFactor of {
      rat : Rational.t,
      piExp : Rational.t
    }
  | MeasuredFactor of {
      value : real,
      stdUnc : real
    }
```

Exact symbolic or empirical linear scale factor relative to coherent base units.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exactfactor"></a>`ExactFactor` | `{ rat : Rational.t, piExp : Rational.t }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-exactfactor.rat"></a>`rat` | `Rational.t` | Exact rational multiplier (\> 0). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-exactfactor.piexp"></a>`piExp` | `Rational.t` | Exact rational exponent of `pi` (e.g., `1` for `deg = pi/180 rad`). |
| <a name="con-measuredfactor"></a>`MeasuredFactor` | `{ value : real, stdUnc : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-measuredfactor.value"></a>`value` | `real` | Empirically determined positive scale factor in base units. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-measuredfactor.stdunc"></a>`stdUnc` | `real` | Non-negative 1-sigma standard uncertainty in base units. |

### <a name="type-prefix"></a>`prefix`

```sml
type prefix = {
  name : string,
  symbol : string,
  unicodeSymbol : string,
  ucumCode : string,
  base : int,
  exponent : int
}
```

Metric SI (10^n) or IEC binary (2^n) scaling prefix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prefix.name"></a>`name` | `string` | Full lowercase English name (e.g., `"kilo"`, `"kibi"`). |
| <a name="fld-prefix.symbol"></a>`symbol` | `string` | Canonical ASCII symbol (e.g., `"k"`, `"u"`, `"Ki"`). |
| <a name="fld-prefix.unicodesymbol"></a>`unicodeSymbol` | `string` | UTF-8 display symbol (e.g., `"k"`, Greek mu, `"Ki"`). |
| <a name="fld-prefix.ucumcode"></a>`ucumCode` | `string` | UCUM case-sensitive prefix code (e.g., `"k"`, `"u"`, `"Ki"`). |
| <a name="fld-prefix.base"></a>`base` | `int` | `10` for SI prefixes or `2` for IEC binary prefixes. |
| <a name="fld-prefix.exponent"></a>`exponent` | `int` | Integer power of `base` (`~30..30` for SI, `10..80` for IEC). |

### <a name="type-scale"></a>`scale`

```sml
datatype scale =
    ScaleLinear
  | ScaleAffine of {offset : factor}
  | ScaleLog of {base : real, refFactor : factor, multiplier : real}
  | ScaleSpecial of {
      id : string,
      name : string,
      toLinear : real -> real,
      fromLinear : real -> real
    }
```

Scale transformation kind linking a unit's numeric value to coherent linear base units.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-scalelinear"></a>`ScaleLinear` |  | Proportional linear scale `x_base = factor * x`. |
| <a name="con-scaleaffine"></a>`ScaleAffine` | `{offset : factor}` | Affine offset scale `x_base = factor * x + offset` (e.g., `degC`, `degF`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scaleaffine.offset"></a>`offset` | `factor` |  |
| <a name="con-scalelog"></a>`ScaleLog` | `{base : real, refFactor : factor, multiplier : real}` | Logarithmic scale `x_base = ref * base^(x / multiplier)` (e.g., `dB`, `dBm`, `Np`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalelog.base"></a>`base` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalelog.reffactor"></a>`refFactor` | `factor` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalelog.multiplier"></a>`multiplier` | `real` |  |
| <a name="con-scalespecial"></a>`ScaleSpecial` | `{ id : string, name : string, toLinear : real -> real, fromLinear : real -> real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalespecial.id"></a>`id` | `string` | Canonical special-scale identifier (e.g., `"ucum:pH"`, `"ucum:degRe"`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalespecial.name"></a>`name` | `string` | Human-readable description of the non-linear transform. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalespecial.tolinear"></a>`toLinear` | `real -> real` | Forward map from special scale reading to linear base units. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalespecial.fromlinear"></a>`fromLinear` | `real -> real` | Inverse map from linear base units to special scale reading. |

### <a name="type-term"></a>`term`

```sml
type term = {
  symbol : string,
  prefix : prefix option,
  exp : Rational.t
}
```

Single symbolic factor inside a compound unit expression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-term.symbol"></a>`symbol` | `string` |  |
| <a name="fld-term.prefix"></a>`prefix` | `prefix option` |  |
| <a name="fld-term.exp"></a>`exp` | `Rational.t` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable physical unit value carrying dimension, symbolic factor, scale, and display terms.

## Factor Algebra

### <a name="val-factorone"></a>`factorOne`

```sml
val factorOne : factor
```

Exact unity factor (`1 * pi^0`).

### <a name="val-factorfromint"></a>`factorFromInt`

```sml
val factorFromInt : int -> factor
```

`factorFromInt n` creates an exact positive integer factor; raises [`UnitError.Error`](../sig/UNIT_ERROR.md#exn-error) (`InvalidArgument`) if `n <= 0`.

### <a name="val-factorfromrational"></a>`factorFromRational`

```sml
val factorFromRational : Rational.t -> factor
```

`factorFromRational q` creates an exact positive rational factor; raises [`UnitError.Error`](../sig/UNIT_ERROR.md#exn-error) (`InvalidArgument`) if `q <= 0`.

### <a name="val-factorfrompi"></a>`factorFromPi`

```sml
val factorFromPi : Rational.t * Rational.t -> factor
```

`factorFromPi (rat, piExp)` creates exact symbolic factor `rat * pi^piExp`.

### <a name="val-factormeasured"></a>`factorMeasured`

```sml
val factorMeasured : real * real -> factor
```

`factorMeasured (value, stdUnc)` creates an empirical conversion factor with 1-sigma uncertainty `stdUnc >= 0`.

### <a name="val-factormul"></a>`factorMul`

```sml
val factorMul : factor * factor -> factor
```

`factorMul (a, b)` multiplies two conversion factors, preserving exactness whenever both operands are exact.

### <a name="val-factordiv"></a>`factorDiv`

```sml
val factorDiv : factor * factor -> factor
```

`factorDiv (a, b)` divides factor `a` by `b`, cancelling exact rational and `pi` powers whenever possible.

### <a name="val-factorinv"></a>`factorInv`

```sml
val factorInv : factor -> factor
```

`factorInv a` computes `1 / a`.

### <a name="val-factorpow"></a>`factorPow`

```sml
val factorPow : factor * int -> factor
```

`factorPow (a, n)` raises factor `a` to integer power `n`.

### <a name="val-factorpowrat"></a>`factorPowRat`

```sml
val factorPowRat : factor * Rational.t -> factor
```

`factorPowRat (a, q)` raises factor `a` to rational power `q`, preserving exactness when exact roots exist.

### <a name="val-factortoreal"></a>`factorToReal`

```sml
val factorToReal : factor -> real
```

`factorToReal a` evaluates `a` as an IEEE-754 binary64 [`real`](../../basis/sig/REAL.md#val-fromint).

### <a name="val-factortorationalopt"></a>`factorToRationalOpt`

```sml
val factorToRationalOpt : factor -> Rational.t option
```

`factorToRationalOpt a` returns `SOME q` iff `a` is an exact rational with `piExp = 0`.

### <a name="val-factorstdunc"></a>`factorStdUnc`

```sml
val factorStdUnc : factor -> real
```

`factorStdUnc a` returns the 1-sigma standard uncertainty of `a` (`0.0` for exact factors).

### <a name="val-factorisexact"></a>`factorIsExact`

```sml
val factorIsExact : factor -> bool
```

`factorIsExact a` returns `true` iff `a` is an [`ExactFactor`](#con-exactfactor).

## Prefix Catalog

### <a name="val-siprefixes"></a>`siPrefixes`

```sml
val siPrefixes : prefix list
```

All 24 official 2022 SI decimal prefixes (`quecto` `10^-30` through `quetta` `10^30`).

### <a name="val-iecprefixes"></a>`iecPrefixes`

```sml
val iecPrefixes : prefix list
```

All 8 official IEC 80000-13 binary prefixes (`kibi` `2^10` through `quebi` `2^80`).

### <a name="val-prefixfactor"></a>`prefixFactor`

```sml
val prefixFactor : prefix -> Rational.t
```

`prefixFactor p` returns the exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) multiplier of prefix `p`.

### <a name="val-lookupprefix"></a>`lookupPrefix`

```sml
val lookupPrefix : string -> prefix option
```

`lookupPrefix s` looks up an SI or IEC prefix by symbol, Unicode symbol, UCUM code, or name.

## Unit Constructors &amp; Modifiers

### <a name="val-dimensionless"></a>`dimensionless`

```sml
val dimensionless : t
```

Dimensionless unity unit (`1`).

### <a name="val-baseunit"></a>`baseUnit`

```sml
val baseUnit : {name : string, symbol : string, dim : Dimension.t} -> t
```

`baseUnit {name, symbol, dim}` creates a coherent linear base unit with factor `1` for `dim`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-baseunit.name"></a>`name` | `string` |  |
| <a name="fld-baseunit.symbol"></a>`symbol` | `string` |  |
| <a name="fld-baseunit.dim"></a>`dim` | `Dimension.t` |  |

### <a name="val-derived"></a>`derived`

```sml
val derived : {name : string, symbol : string, factor : factor, dim : Dimension.t} -> t
```

`derived {name, symbol, factor, dim}` creates a linear derived unit `symbol = factor * base(dim)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-derived.name"></a>`name` | `string` |  |
| <a name="fld-derived.symbol"></a>`symbol` | `string` |  |
| <a name="fld-derived.factor"></a>`factor` | `factor` |  |
| <a name="fld-derived.dim"></a>`dim` | `Dimension.t` |  |

### <a name="val-withprefix"></a>`withPrefix`

```sml
val withPrefix : prefix * t -> t
```

`withPrefix (p, u)` applies SI or IEC prefix `p` to linear unit `u`; raises [`UnitError.Error`](../sig/UNIT_ERROR.md#exn-error) (`AffineScaleError` or `LogScaleError`) on non-linear units.

### <a name="val-withaffine"></a>`withAffine`

```sml
val withAffine : {name : string, symbol : string, factor : factor, offset : factor, dim : Dimension.t} -> t
```

`withAffine {name, symbol, factor, offset, dim}` creates an affine offset unit such as `degC` or `degF`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withaffine.name"></a>`name` | `string` |  |
| <a name="fld-withaffine.symbol"></a>`symbol` | `string` |  |
| <a name="fld-withaffine.factor"></a>`factor` | `factor` |  |
| <a name="fld-withaffine.offset"></a>`offset` | `factor` |  |
| <a name="fld-withaffine.dim"></a>`dim` | `Dimension.t` |  |

### <a name="val-withlog"></a>`withLog`

```sml
val withLog : {
  name : string,
  symbol : string,
  base : real,
  refFactor : factor,
  multiplier : real,
  dim : Dimension.t
} -> t
```

`withLog {name, symbol, base, refFactor, multiplier, dim}` creates a logarithmic unit such as `dB`, `dBm`, or `Np`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withlog.name"></a>`name` | `string` |  |
| <a name="fld-withlog.symbol"></a>`symbol` | `string` |  |
| <a name="fld-withlog.base"></a>`base` | `real` |  |
| <a name="fld-withlog.reffactor"></a>`refFactor` | `factor` |  |
| <a name="fld-withlog.multiplier"></a>`multiplier` | `real` |  |
| <a name="fld-withlog.dim"></a>`dim` | `Dimension.t` |  |

### <a name="val-withspecial"></a>`withSpecial`

```sml
val withSpecial : {
  name : string,
  symbol : string,
  id : string,
  dim : Dimension.t,
  toLinear : real -> real,
  fromLinear : real -> real
} -> t
```

`withSpecial {name, symbol, id, dim, toLinear, fromLinear}` creates a UCUM-style non-linear special unit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withspecial.name"></a>`name` | `string` |  |
| <a name="fld-withspecial.symbol"></a>`symbol` | `string` |  |
| <a name="fld-withspecial.id"></a>`id` | `string` |  |
| <a name="fld-withspecial.dim"></a>`dim` | `Dimension.t` |  |
| <a name="fld-withspecial.tolinear"></a>`toLinear` | `real -> real` |  |
| <a name="fld-withspecial.fromlinear"></a>`fromLinear` | `real -> real` |  |

### <a name="val-withkind"></a>`withKind`

```sml
val withKind : Dimension.quantity_kind * t -> t
```

`withKind (k, u)` retags the quantity kind of `u` to `k`.

### <a name="val-stripkind"></a>`stripKind`

```sml
val stripKind : t -> t
```

`stripKind u` resets the quantity kind of `u` to [`Dimension.KindPlain`](../sig/DIMENSION.md#con-kindplain).

### <a name="val-deltaof"></a>`deltaOf`

```sml
val deltaOf : t -> t
```

`deltaOf u` returns the linear relative/delta unit corresponding to affine unit `u` (identity on linear units).

## Compound Unit Algebra

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (a, b)` multiplies linear units `a` and `b`; raises [`UnitError.Error`](../sig/UNIT_ERROR.md#exn-error) on affine/log/special operands.

### <a name="val-divop"></a>`divOp`

```sml
val divOp : t * t -> t
```

`divOp (a, b)` divides linear unit `a` by `b`; raises [`UnitError.Error`](../sig/UNIT_ERROR.md#exn-error) on affine/log/special operands.

### <a name="val-inv"></a>`inv`

```sml
val inv : t -> t
```

`inv u` returns `1 / u` for linear unit `u`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * int -> t
```

`pow (u, n)` raises linear unit `u` to integer power `n`.

### <a name="val-powrat"></a>`powRat`

```sml
val powRat : t * Rational.t -> t
```

`powRat (u, q)` raises linear unit `u` to exact rational power `q`.

### <a name="val-powratwith"></a>`powRatWith`

```sml
val powRatWith : UnitLimits.t -> t * Rational.t -> t
```

`powRatWith lim (u, q)` raises linear unit `u` to exact rational power `q` enforcing `lim`.

## Inspection &amp; Comparison

### <a name="val-name"></a>`name`

```sml
val name : t -> string
```

`name u` returns the human-readable name of `u`.

### <a name="val-symbol"></a>`symbol`

```sml
val symbol : t -> string
```

`symbol u` returns the canonical ASCII symbol of `u`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> Dimension.t
```

`dimension u` returns the physical [`Dimension.t`](../sig/DIMENSION.md#type-t) of `u`.

### <a name="val-kind"></a>`kind`

```sml
val kind : t -> Dimension.quantity_kind
```

`kind u` returns the ISO 80000 [`Dimension.quantity_kind`](../sig/DIMENSION.md#type-quantity_kind) of `u`.

### <a name="val-factor"></a>`factor`

```sml
val factor : t -> factor
```

`factor u` returns the linear conversion factor of `u` relative to coherent base units.

### <a name="val-scale"></a>`scale`

```sml
val scale : t -> scale
```

`scale u` returns the scale transformation descriptor of `u`.

### <a name="val-terms"></a>`terms`

```sml
val terms : t -> term list
```

`terms u` returns the symbolic factor breakdown of `u`.

### <a name="val-islinear"></a>`isLinear`

```sml
val isLinear : t -> bool
```

`isLinear u` returns `true` iff `scale u = ScaleLinear`.

### <a name="val-isaffine"></a>`isAffine`

```sml
val isAffine : t -> bool
```

`isAffine u` returns `true` iff `scale u` is [`ScaleAffine`](#con-scaleaffine).

### <a name="val-islog"></a>`isLog`

```sml
val isLog : t -> bool
```

`isLog u` returns `true` iff `scale u` is [`ScaleLog`](#con-scalelog).

### <a name="val-isspecial"></a>`isSpecial`

```sml
val isSpecial : t -> bool
```

`isSpecial u` returns `true` iff `scale u` is [`ScaleSpecial`](#con-scalespecial).

### <a name="val-isdimensionless"></a>`isDimensionless`

```sml
val isDimensionless : t -> bool
```

`isDimensionless u` returns `true` iff `Dimension.isDimensionless (dimension u)`.

### <a name="val-iscompatible"></a>`isCompatible`

```sml
val isCompatible : t * t -> bool
```

`isCompatible (a, b)` tests whether `a` and `b` are convertible under [`Dimension.StrictKinds`](../sig/DIMENSION.md#con-strictkinds).

### <a name="val-iscompatiblewith"></a>`isCompatibleWith`

```sml
val isCompatibleWith : Dimension.kind_policy -> t * t -> bool
```

`isCompatibleWith policy (a, b)` tests whether `a` and `b` are convertible under `policy`.

### <a name="val-sameunit"></a>`sameUnit`

```sml
val sameUnit : t * t -> bool
```

`sameUnit (a, b)` tests whether `a` and `b` have identical dimension, factor, scale, and terms.

### <a name="val-samemagnitude"></a>`sameMagnitude`

```sml
val sameMagnitude : t * t -> bool
```

`sameMagnitude (a, b)` tests whether `a` and `b` represent the same physical unit scale (ignoring display aliases).

### <a name="val-compare"></a>`compare`

```sml
val compare : t * t -> order
```

`compare (a, b)` gives a deterministic total order on [`Unit.t`](#type-t).

---

<sub>Generated by runedoc from lib/units/unit\_sig.sml; do not edit.</sub>
