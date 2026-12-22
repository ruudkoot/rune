# signature REAL_INF

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **REAL_INF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 161 of 161 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/real\_inf\_sig.sml](../../../../../lib/math/realinf/real_inf_sig.sml) |

## Synopsis

```sml
signature REAL_INF
structure RealInf :> REAL_INF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RealInf`](../str/RealInf.md) |  | [lib/math/realinf/real\_inf.sml](../../../../../lib/math/realinf/real_inf.sml) |

Demand-driven arbitrary-precision exact real numbers combining an exact
[`Rational.t`](../../../rational/sig/RATIONAL.md#type-t) fast-path, precision-cached Arb ball evaluation, CAS lifting
constructors, always-terminating formatters, and REPL display settings.

[`RealInf.t`](#type-t) is intentionally NOT an `eqtype`: comparisons and decimal
formatting are explicitly budgeted so unseparated zeros such as `sin pi`
never hang.

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Global REPL display controls (display only, never arithmetic)](#global-repl-display-controls-display-only-never-arithmetic) &middot;
[Exact and mathematical constants](#exact-and-mathematical-constants) &middot;
[Constructors and CAS lifting](#constructors-and-cas-lifting) &middot;
[Inspection, approximation and budgeted comparisons](#inspection-approximation-and-budgeted-comparisons) &middot;
[Always-terminating string formatting](#always-terminating-string-formatting) &middot;
[Arithmetic](#arithmetic) &middot;
[Elementary functions](#elementary-functions) &middot;
[Special functions](#special-functions)

## Interface

<pre>
signature REAL_INF =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-repl_style">repl_style</a> =
      <a href="#con-styleauto">StyleAuto</a>
    | <a href="#con-stylefixed">StyleFixed</a>
    | <a href="#con-stylesci">StyleSci</a>
    | <a href="#con-styleball">StyleBall</a>
  exception <a href="#exn-precisionlimit">PrecisionLimit</a> of string
  val <a href="#val-repldigits">replDigits</a> : int ref
  val <a href="#val-replmaxbits">replMaxBits</a> : int ref
  val <a href="#val-replstyle">replStyle</a> : repl_style ref
  val <a href="#val-replascii">replAscii</a> : bool ref
  val <a href="#val-zero">zero</a> : t
  val <a href="#val-one">one</a> : t
  val <a href="#val-negone">negOne</a> : t
  val <a href="#val-pi">pi</a> : t
  val <a href="#val-tau">tau</a> : t
  val <a href="#val-halfpi">halfPi</a> : t
  val <a href="#val-e">e</a> : t
  val <a href="#val-ln2">ln2</a> : t
  val <a href="#val-ln10">ln10</a> : t
  val <a href="#val-eulergamma">eulerGamma</a> : t
  val <a href="#val-catalan">catalan</a> : t
  val <a href="#val-apery">apery</a> : t
  val <a href="#val-goldenratio">goldenRatio</a> : t
  val <a href="#val-sqrt2">sqrt2</a> : t
  val <a href="#val-glaisher">glaisher</a> : t
  val <a href="#val-khinchin">khinchin</a> : t
  val <a href="#val-fromint">fromInt</a> : int -&gt; t
  val <a href="#val-fromintinf">fromIntInf</a> : IntInf.int -&gt; t
  val <a href="#val-fromrational">fromRational</a> : Rational.t -&gt; t
  val <a href="#val-frombigfloat">fromBigFloat</a> : BigFloat.t -&gt; t
  val <a href="#val-fromrealexact">fromRealExact</a> : real -&gt; t
  val <a href="#val-fromstring">fromString</a> : string -&gt; t option
  val <a href="#val-fromballoracle">fromBallOracle</a> : (int -&gt; RealBall.t) -&gt; t
  val <a href="#val-fromadaptive">fromAdaptive</a> : (int -&gt; RealBall.t) -&gt; t
  val <a href="#val-frompolyroot">fromPolyRoot</a> : Rational.t list * RealBall.t -&gt; t
  val <a href="#val-fromintegral">fromIntegral</a> : (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * t * t -&gt; t
  val <a href="#val-isexactrational">isExactRational</a> : t -&gt; bool
  val <a href="#val-torationalexact">toRationalExact</a> : t -&gt; Rational.t option
  val <a href="#val-approxball">approxBall</a> : int -&gt; t -&gt; RealBall.t
  val <a href="#val-approxbigfloat">approxBigFloat</a> : int -&gt; t -&gt; BigFloat.t
  val <a href="#val-toreal">toReal</a> : t -&gt; real
  val <a href="#val-compareat">compareAt</a> : int -&gt; t * t -&gt; order option
  val <a href="#val-decidecompare">decideCompare</a> : {<a href="#fld-decidecompare.maxbits">maxBits</a> : int} -&gt; t * t -&gt; order option
  val <a href="#val-signat">signAt</a> : int -&gt; t -&gt; int option
  val <a href="#val-decidesign">decideSign</a> : {<a href="#fld-decidesign.maxbits">maxBits</a> : int} -&gt; t -&gt; int option
  val <a href="#val-apartat">apartAt</a> : {<a href="#fld-apartat.maxbits">maxBits</a> : int} -&gt; t * t -&gt; bool
  val <a href="#val-floorat">floorAt</a> : {<a href="#fld-floorat.maxbits">maxBits</a> : int} -&gt; t -&gt; IntInf.int option
  val <a href="#val-ceilat">ceilAt</a> : {<a href="#fld-ceilat.maxbits">maxBits</a> : int} -&gt; t -&gt; IntInf.int option
  val <a href="#val-truncat">truncAt</a> : {<a href="#fld-truncat.maxbits">maxBits</a> : int} -&gt; t -&gt; IntInf.int option
  val <a href="#val-roundat">roundAt</a> : {<a href="#fld-roundat.maxbits">maxBits</a> : int} -&gt; t -&gt; IntInf.int option
  val <a href="#val-todecimalfixed">toDecimalFixed</a> : {<a href="#fld-todecimalfixed.digits">digits</a> : int, <a href="#fld-todecimalfixed.maxbits">maxBits</a> : int} -&gt; t -&gt; string
  val <a href="#val-todecimalsci">toDecimalSci</a> : {<a href="#fld-todecimalsci.sigdigits">sigDigits</a> : int, <a href="#fld-todecimalsci.maxbits">maxBits</a> : int} -&gt; t -&gt; string
  val <a href="#val-toballstring">toBallString</a> : {<a href="#fld-toballstring.prec">prec</a> : int, <a href="#fld-toballstring.digits">digits</a> : int} -&gt; t -&gt; string
  val <a href="#val-tostringat">toStringAt</a> : int * t -&gt; string
  val <a href="#val-toreplstring">toReplString</a> : t -&gt; string
  val <a href="#val-pretty">pretty</a> : t -&gt; Compiler.pretty
  val <a href="#val-op-plus">+</a> : t * t -&gt; t
  val <a href="#val-op-minus">-</a> : t * t -&gt; t
  val <a href="#val-op-star">*</a> : t * t -&gt; t
  val <a href="#val-op-slash">/</a> : t * t -&gt; t
  val <a href="#val-op-tilde">~</a> : t -&gt; t
  val <a href="#val-abs">abs</a> : t -&gt; t
  val <a href="#val-inv">inv</a> : t -&gt; t
  val <a href="#val-sqr">sqr</a> : t -&gt; t
  val <a href="#val-sqrt">sqrt</a> : t -&gt; t
  val <a href="#val-cbrt">cbrt</a> : t -&gt; t
  val <a href="#val-rootn">rootN</a> : int * t -&gt; t
  val <a href="#val-powint">powInt</a> : t * IntInf.int -&gt; t
  val <a href="#val-pow">pow</a> : t * t -&gt; t
  val <a href="#val-hypot">hypot</a> : t * t -&gt; t
  val <a href="#val-min">min</a> : t * t -&gt; t
  val <a href="#val-max">max</a> : t * t -&gt; t
  val <a href="#val-agm">agm</a> : t * t -&gt; t
  val <a href="#val-exp">exp</a> : t -&gt; t
  val <a href="#val-expm1">expm1</a> : t -&gt; t
  val <a href="#val-exp2">exp2</a> : t -&gt; t
  val <a href="#val-exp10">exp10</a> : t -&gt; t
  val <a href="#val-ln">ln</a> : t -&gt; t
  val <a href="#val-log1p">log1p</a> : t -&gt; t
  val <a href="#val-log2">log2</a> : t -&gt; t
  val <a href="#val-log10">log10</a> : t -&gt; t
  val <a href="#val-logbase">logBase</a> : t * t -&gt; t
  val <a href="#val-sin">sin</a> : t -&gt; t
  val <a href="#val-cos">cos</a> : t -&gt; t
  val <a href="#val-tan">tan</a> : t -&gt; t
  val <a href="#val-cot">cot</a> : t -&gt; t
  val <a href="#val-sec">sec</a> : t -&gt; t
  val <a href="#val-csc">csc</a> : t -&gt; t
  val <a href="#val-sinpi">sinPi</a> : t -&gt; t
  val <a href="#val-cospi">cosPi</a> : t -&gt; t
  val <a href="#val-tanpi">tanPi</a> : t -&gt; t
  val <a href="#val-sinc">sinc</a> : t -&gt; t
  val <a href="#val-sincpi">sincPi</a> : t -&gt; t
  val <a href="#val-asin">asin</a> : t -&gt; t
  val <a href="#val-acos">acos</a> : t -&gt; t
  val <a href="#val-atan">atan</a> : t -&gt; t
  val <a href="#val-atan2">atan2</a> : t * t -&gt; t
  val <a href="#val-acot">acot</a> : t -&gt; t
  val <a href="#val-asec">asec</a> : t -&gt; t
  val <a href="#val-acsc">acsc</a> : t -&gt; t
  val <a href="#val-sinh">sinh</a> : t -&gt; t
  val <a href="#val-cosh">cosh</a> : t -&gt; t
  val <a href="#val-tanh">tanh</a> : t -&gt; t
  val <a href="#val-coth">coth</a> : t -&gt; t
  val <a href="#val-sech">sech</a> : t -&gt; t
  val <a href="#val-csch">csch</a> : t -&gt; t
  val <a href="#val-asinh">asinh</a> : t -&gt; t
  val <a href="#val-acosh">acosh</a> : t -&gt; t
  val <a href="#val-atanh">atanh</a> : t -&gt; t
  val <a href="#val-acoth">acoth</a> : t -&gt; t
  val <a href="#val-asech">asech</a> : t -&gt; t
  val <a href="#val-acsch">acsch</a> : t -&gt; t
  val <a href="#val-gamma">gamma</a> : t -&gt; t
  val <a href="#val-rgamma">rgamma</a> : t -&gt; t
  val <a href="#val-lgamma">lgamma</a> : t -&gt; t
  val <a href="#val-digamma">digamma</a> : t -&gt; t
  val <a href="#val-polygamma">polygamma</a> : int * t -&gt; t
  val <a href="#val-beta">beta</a> : t * t -&gt; t
  val <a href="#val-lbeta">lbeta</a> : t * t -&gt; t
  val <a href="#val-factorial">factorial</a> : int -&gt; t
  val <a href="#val-risingfactorial">risingFactorial</a> : t * int -&gt; t
  val <a href="#val-binomial">binomial</a> : t * int -&gt; t
  val <a href="#val-lowergamma">lowerGamma</a> : t * t -&gt; t
  val <a href="#val-uppergamma">upperGamma</a> : t * t -&gt; t
  val <a href="#val-reggammap">regGammaP</a> : t * t -&gt; t
  val <a href="#val-reggammaq">regGammaQ</a> : t * t -&gt; t
  val <a href="#val-regbetai">regBetaI</a> : t * t * t -&gt; t
  val <a href="#val-erf">erf</a> : t -&gt; t
  val <a href="#val-erfc">erfc</a> : t -&gt; t
  val <a href="#val-erfi">erfi</a> : t -&gt; t
  val <a href="#val-erfinv">erfinv</a> : t -&gt; t
  val <a href="#val-erfcinv">erfcinv</a> : t -&gt; t
  val <a href="#val-fresnels">fresnelS</a> : t -&gt; t
  val <a href="#val-fresnelc">fresnelC</a> : t -&gt; t
  val <a href="#val-expintei">expIntEi</a> : t -&gt; t
  val <a href="#val-logintli">logIntLi</a> : t -&gt; t
  val <a href="#val-sinintsi">sinIntSi</a> : t -&gt; t
  val <a href="#val-cosintci">cosIntCi</a> : t -&gt; t
  val <a href="#val-sinhintshi">sinhIntShi</a> : t -&gt; t
  val <a href="#val-coshintchi">coshIntChi</a> : t -&gt; t
  val <a href="#val-zeta">zeta</a> : t -&gt; t
  val <a href="#val-hurwitzzeta">hurwitzZeta</a> : t * t -&gt; t
  val <a href="#val-dirichleteta">dirichletEta</a> : t -&gt; t
  val <a href="#val-polylog">polylog</a> : t * t -&gt; t
  val <a href="#val-clausen">clausen</a> : t -&gt; t
  val <a href="#val-besselj">besselJ</a> : t * t -&gt; t
  val <a href="#val-bessely">besselY</a> : t * t -&gt; t
  val <a href="#val-besseli">besselI</a> : t * t -&gt; t
  val <a href="#val-besselk">besselK</a> : t * t -&gt; t
  val <a href="#val-airyai">airyAi</a> : t -&gt; t
  val <a href="#val-airybi">airyBi</a> : t -&gt; t
  val <a href="#val-airyaiprime">airyAiPrime</a> : t -&gt; t
  val <a href="#val-airybiprime">airyBiPrime</a> : t -&gt; t
  val <a href="#val-chebyshevt">chebyshevT</a> : int * t -&gt; t
  val <a href="#val-chebyshevu">chebyshevU</a> : int * t -&gt; t
  val <a href="#val-legendrep">legendreP</a> : int * t -&gt; t
  val <a href="#val-legendreq">legendreQ</a> : int * t -&gt; t
  val <a href="#val-hermiteh">hermiteH</a> : int * t -&gt; t
  val <a href="#val-laguerrel">laguerreL</a> : int * t * t -&gt; t
  val <a href="#val-jacobip">jacobiP</a> : int * t * t * t -&gt; t
  val <a href="#val-gegenbauerc">gegenbauerC</a> : int * t * t -&gt; t
  val <a href="#val-elliptick">ellipticK</a> : t -&gt; t
  val <a href="#val-elliptice">ellipticE</a> : t -&gt; t
  val <a href="#val-lambertw">lambertW</a> : int * t -&gt; t
end
</pre>

## Types and exceptions

### <a name="type-t"></a>`t`

```sml
type t
```

Demand-driven exact real number (abstract, non-`eqtype`).

### <a name="type-repl_style"></a>`repl_style`

```sml
datatype repl_style =
    StyleAuto
  | StyleFixed
  | StyleSci
  | StyleBall
```

Formatting style for REPL display ([`RealInf.replStyle`](#val-replstyle)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-styleauto"></a>`StyleAuto` |  | Print exact rationals cleanly, certified decimals when separated, else spaced plus-minus ball. |
| <a name="con-stylefixed"></a>`StyleFixed` |  | Fixed decimal places ([`replDigits`](#val-repldigits) after point), falling back to ball if unseparated. |
| <a name="con-stylesci"></a>`StyleSci` |  | Scientific notation ([`replDigits`](#val-repldigits) significant digits), falling back to ball if unseparated. |
| <a name="con-styleball"></a>`StyleBall` |  | Always print midpoint-radius ball enclosure (`m +/- r` or UTF-8 plus-minus). |

### <a name="exn-precisionlimit"></a>`PrecisionLimit`

```sml
exception PrecisionLimit of string
```

Raised when a computation exceeds an explicit precision, depth, or resource budget.

## Global REPL display controls (display only, never arithmetic)

### <a name="val-repldigits"></a>`replDigits`

```sml
val replDigits : int ref
```

Default decimal digits printed in the REPL (`20`).

### <a name="val-replmaxbits"></a>`replMaxBits`

```sml
val replMaxBits : int ref
```

Maximum refinement bit budget used during REPL display (`1024`).

### <a name="val-replstyle"></a>`replStyle`

```sml
val replStyle : repl_style ref
```

Formatting style used by REPL pretty-printers ([`StyleAuto`](#con-styleauto)).

### <a name="val-replascii"></a>`replAscii`

```sml
val replAscii : bool ref
```

When `true`, REPL pretty-printers emit ASCII `+/-` instead of UTF-8 plus-minus (`false` by default).

## Exact and mathematical constants

### <a name="val-zero"></a>`zero`

```sml
val zero : t
```

Exact real zero (`0`).

### <a name="val-one"></a>`one`

```sml
val one : t
```

Exact real one (`1`).

### <a name="val-negone"></a>`negOne`

```sml
val negOne : t
```

Exact real minus one (`-1`).

### <a name="val-pi"></a>`pi`

```sml
val pi : t
```

Archimedes' constant `pi = 3.1415926535...`.

### <a name="val-tau"></a>`tau`

```sml
val tau : t
```

Circle constant `tau = 2 * pi`.

### <a name="val-halfpi"></a>`halfPi`

```sml
val halfPi : t
```

Half circle constant `pi / 2`.

### <a name="val-e"></a>`e`

```sml
val e : t
```

Euler's number `e = 2.7182818284...`.

### <a name="val-ln2"></a>`ln2`

```sml
val ln2 : t
```

Natural logarithm of 2 (`ln 2`).

### <a name="val-ln10"></a>`ln10`

```sml
val ln10 : t
```

Natural logarithm of 10 (`ln 10`).

### <a name="val-eulergamma"></a>`eulerGamma`

```sml
val eulerGamma : t
```

Euler-Mascheroni constant `gamma = 0.5772156649...`.

### <a name="val-catalan"></a>`catalan`

```sml
val catalan : t
```

Catalan's constant `G = 0.9159655941...`.

### <a name="val-apery"></a>`apery`

```sml
val apery : t
```

Apery's constant `zeta(3) = 1.2020569031...`.

### <a name="val-goldenratio"></a>`goldenRatio`

```sml
val goldenRatio : t
```

Golden ratio `phi = (1 + sqrt 5) / 2`.

### <a name="val-sqrt2"></a>`sqrt2`

```sml
val sqrt2 : t
```

Square root of 2 (`sqrt 2`).

### <a name="val-glaisher"></a>`glaisher`

```sml
val glaisher : t
```

Glaisher-Kinkelin constant `A`.

### <a name="val-khinchin"></a>`khinchin`

```sml
val khinchin : t
```

Khinchin's constant `K_0`.

## Constructors and CAS lifting

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : int -> t
```

`fromInt n` embeds integer `n` on the exact rational fast-path.

**Example** `toStringAt (5, fromInt 42) = "42"`

### <a name="val-fromintinf"></a>`fromIntInf`

```sml
val fromIntInf : IntInf.int -> t
```

`fromIntInf n` embeds arbitrary-precision integer `n` exactly.

### <a name="val-fromrational"></a>`fromRational`

```sml
val fromRational : Rational.t -> t
```

`fromRational q` embeds exact rational `q` on the fast-path.

### <a name="val-frombigfloat"></a>`fromBigFloat`

```sml
val fromBigFloat : BigFloat.t -> t
```

`fromBigFloat x` embeds finite dyadic [`BigFloat.t`](../sig/BIG_FLOAT.md#type-t) losslessly as an exact rational.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is infinite or `NaN`.

### <a name="val-fromrealexact"></a>`fromRealExact`

```sml
val fromRealExact : real -> t
```

`fromRealExact x` embeds finite IEEE-754 binary64 `x` losslessly as an exact rational.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x` is infinite or `NaN`.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : string -> t option
```

`fromString s` parses an exact integer, rational `"p/q"`, or exact decimal `"3.14e-5"` as an exact rational.

### <a name="val-fromballoracle"></a>`fromBallOracle`

```sml
val fromBallOracle : (int -> RealBall.t) -> t
```

`fromBallOracle f` lifts a certified monotone ball generator `f : int -> RealBall.t` into [`RealInf.t`](#type-t).

### <a name="val-fromadaptive"></a>`fromAdaptive`

```sml
val fromAdaptive : (int -> RealBall.t) -> t
```

`fromAdaptive f` lifts an adaptive precision computation `f : int -> RealBall.t` with caching into [`RealInf.t`](#type-t).

### <a name="val-frompolyroot"></a>`fromPolyRoot`

```sml
val fromPolyRoot : Rational.t list * RealBall.t -> t
```

`fromPolyRoot (coeffs, isolate)` lifts an isolated real root of exact polynomial `sum c_k x^k` into [`RealInf.t`](#type-t).

### <a name="val-fromintegral"></a>`fromIntegral`

```sml
val fromIntegral : (int -> ComplexBall.t -> ComplexBall.t) * t * t -> t
```

`fromIntegral (f, a, b)` lifts a certified holomorphic real definite integral `integral_a^b f(t) dt` into [`RealInf.t`](#type-t).

## Inspection, approximation and budgeted comparisons

### <a name="val-isexactrational"></a>`isExactRational`

```sml
val isExactRational : t -> bool
```

`isExactRational x` returns `true` iff `x` is currently represented on the exact rational fast-path.

### <a name="val-torationalexact"></a>`toRationalExact`

```sml
val toRationalExact : t -> Rational.t option
```

`toRationalExact x` returns `SOME q` iff `x` is on the exact rational fast-path, else `NONE`.

### <a name="val-approxball"></a>`approxBall`

```sml
val approxBall : int -> t -> RealBall.t
```

`approxBall prec x` computes a certified [`RealBall.t`](../sig/REAL_BALL.md#type-t) enclosing `x` to at least `prec` working bits.

### <a name="val-approxbigfloat"></a>`approxBigFloat`

```sml
val approxBigFloat : int -> t -> BigFloat.t
```

`approxBigFloat prec x` approximates `x` as a [`BigFloat.t`](../sig/BIG_FLOAT.md#type-t) at `prec` bits.

### <a name="val-toreal"></a>`toReal`

```sml
val toReal : t -> real
```

`toReal x` rounds `x` to IEEE-754 binary64 (nearest-even when separated within `1024` bits).

### <a name="val-compareat"></a>`compareAt`

```sml
val compareAt : int -> t * t -> order option
```

`compareAt prec (x, y)` returns `SOME ord` if certified at `prec` bits, else `NONE`.

### <a name="val-decidecompare"></a>`decideCompare`

```sml
val decideCompare : {maxBits : int} -> t * t -> order option
```

`decideCompare {maxBits} (x, y)` doubles precision up to `maxBits` to certify order, or `NONE` if unseparated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decidecompare.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-signat"></a>`signAt`

```sml
val signAt : int -> t -> int option
```

`signAt prec x` returns `SOME (~1 | 0 | 1)` if certified at `prec` bits, else `NONE`.

### <a name="val-decidesign"></a>`decideSign`

```sml
val decideSign : {maxBits : int} -> t -> int option
```

`decideSign {maxBits} x` doubles precision up to `maxBits` to certify the sign of `x`, or `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decidesign.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-apartat"></a>`apartAt`

```sml
val apartAt : {maxBits : int} -> t * t -> bool
```

`apartAt {maxBits} (x, y)` returns `true` iff `x <> y` is certified within `maxBits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-apartat.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-floorat"></a>`floorAt`

```sml
val floorAt : {maxBits : int} -> t -> IntInf.int option
```

`floorAt {maxBits} x` returns `SOME (floor x)` if certified within `maxBits`, else `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-floorat.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-ceilat"></a>`ceilAt`

```sml
val ceilAt : {maxBits : int} -> t -> IntInf.int option
```

`ceilAt {maxBits} x` returns `SOME (ceil x)` if certified within `maxBits`, else `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ceilat.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-truncat"></a>`truncAt`

```sml
val truncAt : {maxBits : int} -> t -> IntInf.int option
```

`truncAt {maxBits} x` returns `SOME (trunc x)` if certified within `maxBits`, else `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-truncat.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-roundat"></a>`roundAt`

```sml
val roundAt : {maxBits : int} -> t -> IntInf.int option
```

`roundAt {maxBits} x` returns `SOME (round x)` (ties to even) if certified within `maxBits`, else `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-roundat.maxbits"></a>`maxBits` | `int` |  |

## Always-terminating string formatting

### <a name="val-todecimalfixed"></a>`toDecimalFixed`

```sml
val toDecimalFixed : {digits : int, maxBits : int} -> t -> string
```

`toDecimalFixed {digits, maxBits} x` formats `x` to `digits` places after `.`, or `[m +/- r]` if unseparated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-todecimalfixed.digits"></a>`digits` | `int` |  |
| <a name="fld-todecimalfixed.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-todecimalsci"></a>`toDecimalSci`

```sml
val toDecimalSci : {sigDigits : int, maxBits : int} -> t -> string
```

`toDecimalSci {sigDigits, maxBits} x` formats `x` with `sigDigits` significant digits, or `[m +/- r]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-todecimalsci.sigdigits"></a>`sigDigits` | `int` |  |
| <a name="fld-todecimalsci.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-toballstring"></a>`toBallString`

```sml
val toBallString : {prec : int, digits : int} -> t -> string
```

`toBallString {prec, digits} x` evaluates `x` at `prec` bits and formats `[m +/- r]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toballstring.prec"></a>`prec` | `int` |  |
| <a name="fld-toballstring.digits"></a>`digits` | `int` |  |

### <a name="val-tostringat"></a>`toStringAt`

```sml
val toStringAt : int * t -> string
```

`toStringAt (digits, x)` formats `x` to `digits` significant decimal digits using default budget, never hanging.

### <a name="val-toreplstring"></a>`toReplString`

```sml
val toReplString : t -> string
```

`toReplString x` formats `x` according to `!replDigits`, `!replMaxBits`, and `!replStyle`.

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : t -> Compiler.pretty
```

`pretty x` builds a [`Compiler.pretty`](../../../basis/sig/COMPILER.md#type-pretty) document using current REPL display globals.

## Arithmetic

### <a name="val-op-plus"></a>`+`

```sml
val + : t * t -> t
```

`x + y` returns the exact lazy sum of `x` and `y`.

**Example** `toStringAt (5, fromInt 2 + fromInt 3) = "5"`

### <a name="val-op-minus"></a>`-`

```sml
val - : t * t -> t
```

`x - y` returns the exact lazy difference of `x` and `y`.

### <a name="val-op-star"></a>`*`

```sml
val * : t * t -> t
```

`x * y` returns the exact lazy product of `x` and `y`.

### <a name="val-op-slash"></a>`/`

```sml
val / : t * t -> t
```

`x / y` returns the exact lazy quotient of `x` divided by `y`.

**Raises** [`Div`](../../../basis/sig/GENERAL.md#exn-div) immediately if `y` is exact rational zero.

### <a name="val-op-tilde"></a>`~`

```sml
val ~ : t -> t
```

`~x` returns the exact additive inverse `-x`.

### <a name="val-abs"></a>`abs`

```sml
val abs : t -> t
```

`abs x` returns the exact magnitude `|x|`.

### <a name="val-inv"></a>`inv`

```sml
val inv : t -> t
```

`inv x` returns `1 / x` (raising [`Div`](../../../basis/sig/GENERAL.md#exn-div) immediately if `x` is exact zero).

### <a name="val-sqr"></a>`sqr`

```sml
val sqr : t -> t
```

`sqr x` returns `x^2`.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : t -> t
```

`sqrt x` returns the real square root of `x >= 0`.

### <a name="val-cbrt"></a>`cbrt`

```sml
val cbrt : t -> t
```

`cbrt x` returns the real cube root `x^(1/3)`.

### <a name="val-rootn"></a>`rootN`

```sml
val rootN : int * t -> t
```

`rootN (n, x)` returns the real `n`\-th root of `x` (`n >= 1`).

### <a name="val-powint"></a>`powInt`

```sml
val powInt : t * IntInf.int -> t
```

`powInt (x, n)` returns `x^n` for any arbitrary-precision integer `n`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * t -> t
```

`pow (x, y)` returns `x^y`.

### <a name="val-hypot"></a>`hypot`

```sml
val hypot : t * t -> t
```

`hypot (x, y)` returns `sqrt (x^2 + y^2)`.

### <a name="val-min"></a>`min`

```sml
val min : t * t -> t
```

`min (x, y)` returns `min (x, y)`.

### <a name="val-max"></a>`max`

```sml
val max : t * t -> t
```

`max (x, y)` returns `max (x, y)`.

### <a name="val-agm"></a>`agm`

```sml
val agm : t * t -> t
```

`agm (a, b)` returns the real arithmetic-geometric mean `AGM(a, b)`.

## Elementary functions

### <a name="val-exp"></a>`exp`

```sml
val exp : t -> t
```

`exp x` returns `e^x`.

### <a name="val-expm1"></a>`expm1`

```sml
val expm1 : t -> t
```

`expm1 x` returns `e^x - 1`.

### <a name="val-exp2"></a>`exp2`

```sml
val exp2 : t -> t
```

`exp2 x` returns `2^x`.

### <a name="val-exp10"></a>`exp10`

```sml
val exp10 : t -> t
```

`exp10 x` returns `10^x`.

### <a name="val-ln"></a>`ln`

```sml
val ln : t -> t
```

`ln x` returns the natural logarithm `ln x`.

### <a name="val-log1p"></a>`log1p`

```sml
val log1p : t -> t
```

`log1p x` returns `ln (1 + x)`.

### <a name="val-log2"></a>`log2`

```sml
val log2 : t -> t
```

`log2 x` returns the base-2 logarithm of `x`.

### <a name="val-log10"></a>`log10`

```sml
val log10 : t -> t
```

`log10 x` returns the base-10 logarithm of `x`.

### <a name="val-logbase"></a>`logBase`

```sml
val logBase : t * t -> t
```

`logBase (base, x)` returns `ln x / ln base`.

### <a name="val-sin"></a>`sin`

```sml
val sin : t -> t
```

`sin x` returns `sin x` (radians).

### <a name="val-cos"></a>`cos`

```sml
val cos : t -> t
```

`cos x` returns `cos x` (radians).

### <a name="val-tan"></a>`tan`

```sml
val tan : t -> t
```

`tan x` returns `tan x`.

### <a name="val-cot"></a>`cot`

```sml
val cot : t -> t
```

`cot x` returns `cot x`.

### <a name="val-sec"></a>`sec`

```sml
val sec : t -> t
```

`sec x` returns `sec x`.

### <a name="val-csc"></a>`csc`

```sml
val csc : t -> t
```

`csc x` returns `csc x`.

### <a name="val-sinpi"></a>`sinPi`

```sml
val sinPi : t -> t
```

`sinPi x` returns `sin (pi * x)` exactly at integers and half-integers.

### <a name="val-cospi"></a>`cosPi`

```sml
val cosPi : t -> t
```

`cosPi x` returns `cos (pi * x)` exactly at integers and half-integers.

### <a name="val-tanpi"></a>`tanPi`

```sml
val tanPi : t -> t
```

`tanPi x` returns `tan (pi * x)`.

### <a name="val-sinc"></a>`sinc`

```sml
val sinc : t -> t
```

`sinc x` returns `sin x / x`.

### <a name="val-sincpi"></a>`sincPi`

```sml
val sincPi : t -> t
```

`sincPi x` returns `sin (pi * x) / (pi * x)`.

### <a name="val-asin"></a>`asin`

```sml
val asin : t -> t
```

`asin x` returns `arcsin x`.

### <a name="val-acos"></a>`acos`

```sml
val acos : t -> t
```

`acos x` returns `arccos x`.

### <a name="val-atan"></a>`atan`

```sml
val atan : t -> t
```

`atan x` returns `arctan x`.

### <a name="val-atan2"></a>`atan2`

```sml
val atan2 : t * t -> t
```

`atan2 (y, x)` returns the quadrant-aware angle in `(-pi, pi]`.

### <a name="val-acot"></a>`acot`

```sml
val acot : t -> t
```

`acot x` returns `arccot x`.

### <a name="val-asec"></a>`asec`

```sml
val asec : t -> t
```

`asec x` returns `arcsec x`.

### <a name="val-acsc"></a>`acsc`

```sml
val acsc : t -> t
```

`acsc x` returns `arccsc x`.

### <a name="val-sinh"></a>`sinh`

```sml
val sinh : t -> t
```

`sinh x` returns `sinh x`.

### <a name="val-cosh"></a>`cosh`

```sml
val cosh : t -> t
```

`cosh x` returns `cosh x`.

### <a name="val-tanh"></a>`tanh`

```sml
val tanh : t -> t
```

`tanh x` returns `tanh x`.

### <a name="val-coth"></a>`coth`

```sml
val coth : t -> t
```

`coth x` returns `coth x`.

### <a name="val-sech"></a>`sech`

```sml
val sech : t -> t
```

`sech x` returns `sech x`.

### <a name="val-csch"></a>`csch`

```sml
val csch : t -> t
```

`csch x` returns `csch x`.

### <a name="val-asinh"></a>`asinh`

```sml
val asinh : t -> t
```

`asinh x` returns `arsinh x`.

### <a name="val-acosh"></a>`acosh`

```sml
val acosh : t -> t
```

`acosh x` returns `arcosh x`.

### <a name="val-atanh"></a>`atanh`

```sml
val atanh : t -> t
```

`atanh x` returns `artanh x`.

### <a name="val-acoth"></a>`acoth`

```sml
val acoth : t -> t
```

`acoth x` returns `arcoth x`.

### <a name="val-asech"></a>`asech`

```sml
val asech : t -> t
```

`asech x` returns `arsech x`.

### <a name="val-acsch"></a>`acsch`

```sml
val acsch : t -> t
```

`acsch x` returns `arcsch x`.

## Special functions

### <a name="val-gamma"></a>`gamma`

```sml
val gamma : t -> t
```

`gamma x` returns Euler `Gamma(x)`.

### <a name="val-rgamma"></a>`rgamma`

```sml
val rgamma : t -> t
```

`rgamma x` returns `1 / Gamma(x)`.

### <a name="val-lgamma"></a>`lgamma`

```sml
val lgamma : t -> t
```

`lgamma x` returns `ln (Gamma(x))` for `x > 0`.

### <a name="val-digamma"></a>`digamma`

```sml
val digamma : t -> t
```

`digamma x` returns `psi(x)`.

### <a name="val-polygamma"></a>`polygamma`

```sml
val polygamma : int * t -> t
```

`polygamma (n, x)` returns `psi^(n)(x)` (`n >= 0`).

### <a name="val-beta"></a>`beta`

```sml
val beta : t * t -> t
```

`beta (a, b)` returns Euler `B(a, b)`.

### <a name="val-lbeta"></a>`lbeta`

```sml
val lbeta : t * t -> t
```

`lbeta (a, b)` returns `ln B(a, b)`.

### <a name="val-factorial"></a>`factorial`

```sml
val factorial : int -> t
```

`factorial n` returns `n!` as an exact rational [`RealInf.t`](#type-t) (`n >= 0`).

### <a name="val-risingfactorial"></a>`risingFactorial`

```sml
val risingFactorial : t * int -> t
```

`risingFactorial (x, n)` returns Pochhammer `(x)_n`.

### <a name="val-binomial"></a>`binomial`

```sml
val binomial : t * int -> t
```

`binomial (x, k)` returns generalized binomial `C(x, k)`.

### <a name="val-lowergamma"></a>`lowerGamma`

```sml
val lowerGamma : t * t -> t
```

`lowerGamma (s, x)` returns lower incomplete gamma `gamma(s, x)`.

### <a name="val-uppergamma"></a>`upperGamma`

```sml
val upperGamma : t * t -> t
```

`upperGamma (s, x)` returns upper incomplete gamma `Gamma(s, x)`.

### <a name="val-reggammap"></a>`regGammaP`

```sml
val regGammaP : t * t -> t
```

`regGammaP (a, x)` returns regularized lower incomplete gamma `P(a, x)`.

### <a name="val-reggammaq"></a>`regGammaQ`

```sml
val regGammaQ : t * t -> t
```

`regGammaQ (a, x)` returns regularized upper incomplete gamma `Q(a, x)`.

### <a name="val-regbetai"></a>`regBetaI`

```sml
val regBetaI : t * t * t -> t
```

`regBetaI (a, b, x)` returns regularized incomplete beta `I_x(a, b)`.

### <a name="val-erf"></a>`erf`

```sml
val erf : t -> t
```

`erf x` returns Gauss error function `erf x`.

### <a name="val-erfc"></a>`erfc`

```sml
val erfc : t -> t
```

`erfc x` returns complementary error function `erfc x`.

### <a name="val-erfi"></a>`erfi`

```sml
val erfi : t -> t
```

`erfi x` returns imaginary error function `erfi x`.

### <a name="val-erfinv"></a>`erfinv`

```sml
val erfinv : t -> t
```

`erfinv y` returns inverse error function on `(-1, 1)`.

### <a name="val-erfcinv"></a>`erfcinv`

```sml
val erfcinv : t -> t
```

`erfcinv y` returns inverse complementary error function on `(0, 2)`.

### <a name="val-fresnels"></a>`fresnelS`

```sml
val fresnelS : t -> t
```

`fresnelS x` returns Fresnel sine integral `S(x)`.

### <a name="val-fresnelc"></a>`fresnelC`

```sml
val fresnelC : t -> t
```

`fresnelC x` returns Fresnel cosine integral `C(x)`.

### <a name="val-expintei"></a>`expIntEi`

```sml
val expIntEi : t -> t
```

`expIntEi x` returns exponential integral `Ei(x)`.

### <a name="val-logintli"></a>`logIntLi`

```sml
val logIntLi : t -> t
```

`logIntLi x` returns logarithmic integral `li(x)`.

### <a name="val-sinintsi"></a>`sinIntSi`

```sml
val sinIntSi : t -> t
```

`sinIntSi x` returns sine integral `Si(x)`.

### <a name="val-cosintci"></a>`cosIntCi`

```sml
val cosIntCi : t -> t
```

`cosIntCi x` returns cosine integral `Ci(x)`.

### <a name="val-sinhintshi"></a>`sinhIntShi`

```sml
val sinhIntShi : t -> t
```

`sinhIntShi x` returns hyperbolic sine integral `Shi(x)`.

### <a name="val-coshintchi"></a>`coshIntChi`

```sml
val coshIntChi : t -> t
```

`coshIntChi x` returns hyperbolic cosine integral `Chi(x)`.

### <a name="val-zeta"></a>`zeta`

```sml
val zeta : t -> t
```

`zeta s` returns the real Riemann zeta function `zeta(s)`.

### <a name="val-hurwitzzeta"></a>`hurwitzZeta`

```sml
val hurwitzZeta : t * t -> t
```

`hurwitzZeta (s, a)` returns real Hurwitz zeta `zeta(s, a)`.

### <a name="val-dirichleteta"></a>`dirichletEta`

```sml
val dirichletEta : t -> t
```

`dirichletEta s` returns Dirichlet eta `eta(s)`.

### <a name="val-polylog"></a>`polylog`

```sml
val polylog : t * t -> t
```

`polylog (s, x)` returns real polylogarithm `Li_s(x)` for `x < 1`.

### <a name="val-clausen"></a>`clausen`

```sml
val clausen : t -> t
```

`clausen x` returns Clausen function `Cl_2(x)`.

### <a name="val-besselj"></a>`besselJ`

```sml
val besselJ : t * t -> t
```

`besselJ (nu, x)` returns real Bessel `J_nu(x)`.

### <a name="val-bessely"></a>`besselY`

```sml
val besselY : t * t -> t
```

`besselY (nu, x)` returns real Bessel `Y_nu(x)`.

### <a name="val-besseli"></a>`besselI`

```sml
val besselI : t * t -> t
```

`besselI (nu, x)` returns real modified Bessel `I_nu(x)`.

### <a name="val-besselk"></a>`besselK`

```sml
val besselK : t * t -> t
```

`besselK (nu, x)` returns real modified Bessel `K_nu(x)`.

### <a name="val-airyai"></a>`airyAi`

```sml
val airyAi : t -> t
```

`airyAi x` returns Airy `Ai(x)`.

### <a name="val-airybi"></a>`airyBi`

```sml
val airyBi : t -> t
```

`airyBi x` returns Airy `Bi(x)`.

### <a name="val-airyaiprime"></a>`airyAiPrime`

```sml
val airyAiPrime : t -> t
```

`airyAiPrime x` returns Airy `Ai'(x)`.

### <a name="val-airybiprime"></a>`airyBiPrime`

```sml
val airyBiPrime : t -> t
```

`airyBiPrime x` returns Airy `Bi'(x)`.

### <a name="val-chebyshevt"></a>`chebyshevT`

```sml
val chebyshevT : int * t -> t
```

`chebyshevT (n, x)` returns Chebyshev `T_n(x)`.

### <a name="val-chebyshevu"></a>`chebyshevU`

```sml
val chebyshevU : int * t -> t
```

`chebyshevU (n, x)` returns Chebyshev `U_n(x)`.

### <a name="val-legendrep"></a>`legendreP`

```sml
val legendreP : int * t -> t
```

`legendreP (n, x)` returns Legendre `P_n(x)`.

### <a name="val-legendreq"></a>`legendreQ`

```sml
val legendreQ : int * t -> t
```

`legendreQ (n, x)` returns Legendre `Q_n(x)`.

### <a name="val-hermiteh"></a>`hermiteH`

```sml
val hermiteH : int * t -> t
```

`hermiteH (n, x)` returns Hermite `H_n(x)`.

### <a name="val-laguerrel"></a>`laguerreL`

```sml
val laguerreL : int * t * t -> t
```

`laguerreL (n, alpha, x)` returns generalized Laguerre `L_n^(alpha)(x)`.

### <a name="val-jacobip"></a>`jacobiP`

```sml
val jacobiP : int * t * t * t -> t
```

`jacobiP (n, alpha, beta, x)` returns Jacobi `P_n^(alpha, beta)(x)`.

### <a name="val-gegenbauerc"></a>`gegenbauerC`

```sml
val gegenbauerC : int * t * t -> t
```

`gegenbauerC (n, lambda, x)` returns Gegenbauer `C_n^(lambda)(x)`.

### <a name="val-elliptick"></a>`ellipticK`

```sml
val ellipticK : t -> t
```

`ellipticK m` returns complete elliptic integral `K(m)` for `m < 1`.

### <a name="val-elliptice"></a>`ellipticE`

```sml
val ellipticE : t -> t
```

`ellipticE m` returns complete elliptic integral `E(m)` for `m <= 1`.

### <a name="val-lambertw"></a>`lambertW`

```sml
val lambertW : int * t -> t
```

`lambertW (branch, x)` returns real Lambert `W_0(x)` (`branch = 0`) or `W_{-1}(x)` (`branch = ~1`).

---

<sub>Generated by runedoc from lib/math/realinf/real\_inf\_sig.sml; do not edit.</sub>
