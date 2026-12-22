# signature COMPLEX_INF

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **COMPLEX_INF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 115 of 115 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/complex\_inf\_sig.sml](../../../../../lib/math/realinf/complex_inf_sig.sml) |

## Synopsis

```sml
signature COMPLEX_INF
structure ComplexInf :> COMPLEX_INF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ComplexInf`](../str/ComplexInf.md) |  | [lib/math/realinf/complex\_inf.sml](../../../../../lib/math/realinf/complex_inf.sml) |

Demand-driven arbitrary-precision exact complex numbers combining an exact
Gaussian-rational fast-path, precision-cached Arb [`ComplexBall.t`](../sig/COMPLEX_BALL.md#type-t) evaluation,
NIST DLMF principal branch cuts, CAS lifting, and REPL formatting.

## Contents

[Types](#types) &middot;
[Constants, constructors and CAS lifting](#constants-constructors-and-cas-lifting) &middot;
[Projections, exact fast-path and certified separation](#projections-exact-fast-path-and-certified-separation) &middot;
[Always-terminating formatting](#always-terminating-formatting) &middot;
[Arithmetic](#arithmetic) &middot;
[Complex elementary functions](#complex-elementary-functions) &middot;
[Complex special, hypergeometric, theta and Weierstrass elliptic functions](#complex-special-hypergeometric-theta-and-weierstrass-elliptic-functions)

## Interface

<pre>
signature COMPLEX_INF =
sig
  type <a href="#type-t">t</a>
  val <a href="#val-zero">zero</a> : t
  val <a href="#val-one">one</a> : t
  val <a href="#val-i">i</a> : t
  val <a href="#val-rect">rect</a> : RealInf.t * RealInf.t -&gt; t
  val <a href="#val-polar">polar</a> : RealInf.t * RealInf.t -&gt; t
  val <a href="#val-fromrealinf">fromRealInf</a> : RealInf.t -&gt; t
  val <a href="#val-fromint">fromInt</a> : int -&gt; t
  val <a href="#val-fromintinf">fromIntInf</a> : IntInf.int -&gt; t
  val <a href="#val-fromrational">fromRational</a> : Rational.t -&gt; t
  val <a href="#val-fromrationalpair">fromRationalPair</a> : Rational.t * Rational.t -&gt; t
  val <a href="#val-fromstring">fromString</a> : string -&gt; t option
  val <a href="#val-fromballoracle">fromBallOracle</a> : (int -&gt; ComplexBall.t) -&gt; t
  val <a href="#val-fromadaptive">fromAdaptive</a> : (int -&gt; ComplexBall.t) -&gt; t
  val <a href="#val-frompolyroot">fromPolyRoot</a> : Rational.t list * ComplexBall.t -&gt; t
  val <a href="#val-fromintegral">fromIntegral</a> : (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * t * t -&gt; t
  val <a href="#val-re">re</a> : t -&gt; RealInf.t
  val <a href="#val-im">im</a> : t -&gt; RealInf.t
  val <a href="#val-conj">conj</a> : t -&gt; t
  val <a href="#val-abs">abs</a> : t -&gt; RealInf.t
  val <a href="#val-abssq">absSq</a> : t -&gt; RealInf.t
  val <a href="#val-arg">arg</a> : t -&gt; RealInf.t
  val <a href="#val-isexactgaussianrat">isExactGaussianRat</a> : t -&gt; bool
  val <a href="#val-togaussianratexact">toGaussianRatExact</a> : t -&gt; (Rational.t * Rational.t) option
  val <a href="#val-approxball">approxBall</a> : int -&gt; t -&gt; ComplexBall.t
  val <a href="#val-decidezero">decideZero</a> : {<a href="#fld-decidezero.maxbits">maxBits</a> : int} -&gt; t -&gt; bool option
  val <a href="#val-apartat">apartAt</a> : {<a href="#fld-apartat.maxbits">maxBits</a> : int} -&gt; t * t -&gt; bool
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
  val <a href="#val-inv">inv</a> : t -&gt; t
  val <a href="#val-sqr">sqr</a> : t -&gt; t
  val <a href="#val-scale">scale</a> : RealInf.t * t -&gt; t
  val <a href="#val-powint">powInt</a> : t * IntInf.int -&gt; t
  val <a href="#val-pow">pow</a> : t * t -&gt; t
  val <a href="#val-sqrt">sqrt</a> : t -&gt; t
  val <a href="#val-agm">agm</a> : t * t -&gt; t
  val <a href="#val-exp">exp</a> : t -&gt; t
  val <a href="#val-expm1">expm1</a> : t -&gt; t
  val <a href="#val-exppii">expPiI</a> : t -&gt; t
  val <a href="#val-ln">ln</a> : t -&gt; t
  val <a href="#val-log1p">log1p</a> : t -&gt; t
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
  val <a href="#val-acot">acot</a> : t -&gt; t
  val <a href="#val-sinh">sinh</a> : t -&gt; t
  val <a href="#val-cosh">cosh</a> : t -&gt; t
  val <a href="#val-tanh">tanh</a> : t -&gt; t
  val <a href="#val-coth">coth</a> : t -&gt; t
  val <a href="#val-asinh">asinh</a> : t -&gt; t
  val <a href="#val-acosh">acosh</a> : t -&gt; t
  val <a href="#val-atanh">atanh</a> : t -&gt; t
  val <a href="#val-gamma">gamma</a> : t -&gt; t
  val <a href="#val-rgamma">rgamma</a> : t -&gt; t
  val <a href="#val-lgamma">lgamma</a> : t -&gt; t
  val <a href="#val-digamma">digamma</a> : t -&gt; t
  val <a href="#val-polygamma">polygamma</a> : int * t -&gt; t
  val <a href="#val-beta">beta</a> : t * t -&gt; t
  val <a href="#val-risingfactorial">risingFactorial</a> : t * int -&gt; t
  val <a href="#val-lowergamma">lowerGamma</a> : t * t -&gt; t
  val <a href="#val-uppergamma">upperGamma</a> : t * t -&gt; t
  val <a href="#val-erf">erf</a> : t -&gt; t
  val <a href="#val-erfc">erfc</a> : t -&gt; t
  val <a href="#val-erfi">erfi</a> : t -&gt; t
  val <a href="#val-expinte1">expIntE1</a> : t -&gt; t
  val <a href="#val-expinten">expIntEn</a> : int * t -&gt; t
  val <a href="#val-zeta">zeta</a> : t -&gt; t
  val <a href="#val-hurwitzzeta">hurwitzZeta</a> : t * t -&gt; t
  val <a href="#val-dirichleteta">dirichletEta</a> : t -&gt; t
  val <a href="#val-polylog">polylog</a> : t * t -&gt; t
  val <a href="#val-besselj">besselJ</a> : t * t -&gt; t
  val <a href="#val-bessely">besselY</a> : t * t -&gt; t
  val <a href="#val-besseli">besselI</a> : t * t -&gt; t
  val <a href="#val-besselk">besselK</a> : t * t -&gt; t
  val <a href="#val-airyai">airyAi</a> : t -&gt; t
  val <a href="#val-airybi">airyBi</a> : t -&gt; t
  val <a href="#val-airyaiprime">airyAiPrime</a> : t -&gt; t
  val <a href="#val-airybiprime">airyBiPrime</a> : t -&gt; t
  val <a href="#val-hypergeom0f1">hypergeom0F1</a> : t * t -&gt; t
  val <a href="#val-hypergeom1f1">hypergeom1F1</a> : t * t * t -&gt; t
  val <a href="#val-hypergeom2f1">hypergeom2F1</a> : t * t * t * t -&gt; t
  val <a href="#val-hypergeompfq">hypergeomPFQ</a> : t list * t list * t -&gt; t
  val <a href="#val-elliptick">ellipticK</a> : t -&gt; t
  val <a href="#val-elliptice">ellipticE</a> : t -&gt; t
  val <a href="#val-ellipticpi">ellipticPi</a> : t * t -&gt; t
  val <a href="#val-carlsonrf">carlsonRF</a> : t * t * t -&gt; t
  val <a href="#val-carlsonrd">carlsonRD</a> : t * t * t -&gt; t
  val <a href="#val-carlsonrj">carlsonRJ</a> : t * t * t * t -&gt; t
  val <a href="#val-jacobitheta">jacobiTheta</a> : t * t -&gt; {<a href="#fld-jacobitheta.t1">t1</a> : t, <a href="#fld-jacobitheta.t2">t2</a> : t, <a href="#fld-jacobitheta.t3">t3</a> : t, <a href="#fld-jacobitheta.t4">t4</a> : t}
  val <a href="#val-weierstrassinvariants">weierstrassInvariants</a> : t -&gt; {<a href="#fld-weierstrassinvariants.g2">g2</a> : t, <a href="#fld-weierstrassinvariants.g3">g3</a> : t, <a href="#fld-weierstrassinvariants.delta">delta</a> : t}
  val <a href="#val-weierstrassp">weierstrassP</a> : t * t -&gt; t
  val <a href="#val-weierstrasspprime">weierstrassPPrime</a> : t * t -&gt; t
  val <a href="#val-weierstrasszeta">weierstrassZeta</a> : t * t -&gt; t
  val <a href="#val-weierstrasssigma">weierstrassSigma</a> : t * t -&gt; t
  val <a href="#val-lambertw">lambertW</a> : int * t -&gt; t
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Demand-driven exact complex number (abstract, non-`eqtype`).

## Constants, constructors and CAS lifting

### <a name="val-zero"></a>`zero`

```sml
val zero : t
```

Exact complex zero `0 + 0i`.

### <a name="val-one"></a>`one`

```sml
val one : t
```

Exact complex one `1 + 0i`.

### <a name="val-i"></a>`i`

```sml
val i : t
```

Exact imaginary unit `0 + 1i`.

### <a name="val-rect"></a>`rect`

```sml
val rect : RealInf.t * RealInf.t -> t
```

`rect (re, im)` constructs `re + i * im`.

**Example** `isExactGaussianRat (rect (RealInf.fromInt 3, RealInf.fromInt 4))`

### <a name="val-polar"></a>`polar`

```sml
val polar : RealInf.t * RealInf.t -> t
```

`polar (r, theta)` constructs `r * (cos theta + i * sin theta)`.

### <a name="val-fromrealinf"></a>`fromRealInf`

```sml
val fromRealInf : RealInf.t -> t
```

`fromRealInf x` embeds `x` as `x + 0i`.

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : int -> t
```

`fromInt n` embeds integer `n` as `n + 0i`.

### <a name="val-fromintinf"></a>`fromIntInf`

```sml
val fromIntInf : IntInf.int -> t
```

`fromIntInf n` embeds arbitrary-precision integer `n` as `n + 0i`.

### <a name="val-fromrational"></a>`fromRational`

```sml
val fromRational : Rational.t -> t
```

`fromRational q` embeds exact rational `q` as `q + 0i`.

### <a name="val-fromrationalpair"></a>`fromRationalPair`

```sml
val fromRationalPair : Rational.t * Rational.t -> t
```

`fromRationalPair (re, im)` constructs an exact Gaussian rational `re + i * im`.

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : string -> t option
```

`fromString s` parses `"a"`, `"bi"`, `"b*i"`, `"a + bi"`, or `"a + b*i"` into an exact Gaussian rational [`ComplexInf.t`](#type-t).

### <a name="val-fromballoracle"></a>`fromBallOracle`

```sml
val fromBallOracle : (int -> ComplexBall.t) -> t
```

`fromBallOracle f` lifts a certified monotone complex ball generator `f : int -> ComplexBall.t`.

### <a name="val-fromadaptive"></a>`fromAdaptive`

```sml
val fromAdaptive : (int -> ComplexBall.t) -> t
```

`fromAdaptive f` lifts an adaptive precision computation `f : int -> ComplexBall.t` with caching.

### <a name="val-frompolyroot"></a>`fromPolyRoot`

```sml
val fromPolyRoot : Rational.t list * ComplexBall.t -> t
```

`fromPolyRoot (coeffs, box)` lifts an isolated complex root of exact polynomial `sum c_k z^k`.

### <a name="val-fromintegral"></a>`fromIntegral`

```sml
val fromIntegral : (int -> ComplexBall.t -> ComplexBall.t) * t * t -> t
```

`fromIntegral (f, a, b)` lifts a certified complex line integral along `[a, b]` into [`ComplexInf.t`](#type-t).

## Projections, exact fast-path and certified separation

### <a name="val-re"></a>`re`

```sml
val re : t -> RealInf.t
```

`re z` returns the real part of `z` as a [`RealInf.t`](../sig/REAL_INF.md#type-t).

### <a name="val-im"></a>`im`

```sml
val im : t -> RealInf.t
```

`im z` returns the imaginary part of `z` as a [`RealInf.t`](../sig/REAL_INF.md#type-t).

### <a name="val-conj"></a>`conj`

```sml
val conj : t -> t
```

`conj z` returns the complex conjugate `re z - i * im z`.

### <a name="val-abs"></a>`abs`

```sml
val abs : t -> RealInf.t
```

`abs z` returns the exact modulus `|z|` as a [`RealInf.t`](../sig/REAL_INF.md#type-t).

### <a name="val-abssq"></a>`absSq`

```sml
val absSq : t -> RealInf.t
```

`absSq z` returns `|z|^2 = re^2 + im^2` as a [`RealInf.t`](../sig/REAL_INF.md#type-t).

### <a name="val-arg"></a>`arg`

```sml
val arg : t -> RealInf.t
```

`arg z` returns the principal argument of `z` in `(-pi, pi]` as a [`RealInf.t`](../sig/REAL_INF.md#type-t).

### <a name="val-isexactgaussianrat"></a>`isExactGaussianRat`

```sml
val isExactGaussianRat : t -> bool
```

`isExactGaussianRat z` returns `true` iff `z` is on the exact Gaussian-rational fast-path.

### <a name="val-togaussianratexact"></a>`toGaussianRatExact`

```sml
val toGaussianRatExact : t -> (Rational.t * Rational.t) option
```

`toGaussianRatExact z` returns `SOME (re, im)` iff `z` is an exact Gaussian rational, else `NONE`.

### <a name="val-approxball"></a>`approxBall`

```sml
val approxBall : int -> t -> ComplexBall.t
```

`approxBall prec z` computes a certified [`ComplexBall.t`](../sig/COMPLEX_BALL.md#type-t) enclosing `z` to at least `prec` bits.

### <a name="val-decidezero"></a>`decideZero`

```sml
val decideZero : {maxBits : int} -> t -> bool option
```

`decideZero {maxBits} z` returns `SOME true` if exact zero, `SOME false` if proven nonzero, else `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decidezero.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-apartat"></a>`apartAt`

```sml
val apartAt : {maxBits : int} -> t * t -> bool
```

`apartAt {maxBits} (z, w)` returns `true` iff `z <> w` is certified within `maxBits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-apartat.maxbits"></a>`maxBits` | `int` |  |

## Always-terminating formatting

### <a name="val-todecimalfixed"></a>`toDecimalFixed`

```sml
val toDecimalFixed : {digits : int, maxBits : int} -> t -> string
```

`toDecimalFixed {digits, maxBits} z` formats `z` to `digits` places per component, never hanging.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-todecimalfixed.digits"></a>`digits` | `int` |  |
| <a name="fld-todecimalfixed.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-todecimalsci"></a>`toDecimalSci`

```sml
val toDecimalSci : {sigDigits : int, maxBits : int} -> t -> string
```

`toDecimalSci {sigDigits, maxBits} z` formats `z` with `sigDigits` significant digits per component.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-todecimalsci.sigdigits"></a>`sigDigits` | `int` |  |
| <a name="fld-todecimalsci.maxbits"></a>`maxBits` | `int` |  |

### <a name="val-toballstring"></a>`toBallString`

```sml
val toBallString : {prec : int, digits : int} -> t -> string
```

`toBallString {prec, digits} z` evaluates `z` at `prec` bits and formats rectangular balls.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toballstring.prec"></a>`prec` | `int` |  |
| <a name="fld-toballstring.digits"></a>`digits` | `int` |  |

### <a name="val-tostringat"></a>`toStringAt`

```sml
val toStringAt : int * t -> string
```

`toStringAt (digits, z)` formats `z` to `digits` significant decimal digits using default budget.

### <a name="val-toreplstring"></a>`toReplString`

```sml
val toReplString : t -> string
```

`toReplString z` formats `z` according to [`RealInf.replDigits`](../sig/REAL_INF.md#val-repldigits), `replMaxBits`, and `replStyle`.

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : t -> Compiler.pretty
```

`pretty z` builds a [`Compiler.pretty`](../../../basis/sig/COMPILER.md#type-pretty) document using current REPL display globals.

## Arithmetic

### <a name="val-op-plus"></a>`+`

```sml
val + : t * t -> t
```

`z + w` returns the exact lazy complex sum of `z` and `w`.

### <a name="val-op-minus"></a>`-`

```sml
val - : t * t -> t
```

`z - w` returns the exact lazy complex difference of `z` and `w`.

### <a name="val-op-star"></a>`*`

```sml
val * : t * t -> t
```

`z * w` returns the exact lazy complex product of `z` and `w`.

### <a name="val-op-slash"></a>`/`

```sml
val / : t * t -> t
```

`z / w` returns the exact lazy complex quotient (raising [`Div`](../../../basis/sig/GENERAL.md#exn-div) immediately if `w` is exact zero).

### <a name="val-op-tilde"></a>`~`

```sml
val ~ : t -> t
```

`~z` returns the exact additive inverse `-z`.

### <a name="val-inv"></a>`inv`

```sml
val inv : t -> t
```

`inv z` returns `1 / z`.

### <a name="val-sqr"></a>`sqr`

```sml
val sqr : t -> t
```

`sqr z` returns `z^2`.

### <a name="val-scale"></a>`scale`

```sml
val scale : RealInf.t * t -> t
```

`scale (s, z)` scales `z` by real scalar `s`.

### <a name="val-powint"></a>`powInt`

```sml
val powInt : t * IntInf.int -> t
```

`powInt (z, n)` returns `z^n` for any arbitrary-precision integer `n`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * t -> t
```

`pow (z, w)` returns the principal complex power `z^w`.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : t -> t
```

`sqrt z` returns the principal complex square root (`Re >= 0`, cut on `(-inf, 0)`).

### <a name="val-agm"></a>`agm`

```sml
val agm : t * t -> t
```

`agm (a, b)` returns the complex arithmetic-geometric mean `AGM(a, b)`.

## Complex elementary functions

### <a name="val-exp"></a>`exp`

```sml
val exp : t -> t
```

`exp z` returns `e^z`.

### <a name="val-expm1"></a>`expm1`

```sml
val expm1 : t -> t
```

`expm1 z` returns `e^z - 1`.

### <a name="val-exppii"></a>`expPiI`

```sml
val expPiI : t -> t
```

`expPiI z` returns `e^(i * pi * z)`.

### <a name="val-ln"></a>`ln`

```sml
val ln : t -> t
```

`ln z` returns the principal complex logarithm (cut `(-inf, 0]`).

### <a name="val-log1p"></a>`log1p`

```sml
val log1p : t -> t
```

`log1p z` returns `ln (1 + z)`.

### <a name="val-sin"></a>`sin`

```sml
val sin : t -> t
```

`sin z` returns complex `sin z`.

### <a name="val-cos"></a>`cos`

```sml
val cos : t -> t
```

`cos z` returns complex `cos z`.

### <a name="val-tan"></a>`tan`

```sml
val tan : t -> t
```

`tan z` returns complex `tan z`.

### <a name="val-cot"></a>`cot`

```sml
val cot : t -> t
```

`cot z` returns complex `cot z`.

### <a name="val-sec"></a>`sec`

```sml
val sec : t -> t
```

`sec z` returns complex `sec z`.

### <a name="val-csc"></a>`csc`

```sml
val csc : t -> t
```

`csc z` returns complex `csc z`.

### <a name="val-sinpi"></a>`sinPi`

```sml
val sinPi : t -> t
```

`sinPi z` returns `sin (pi * z)`.

### <a name="val-cospi"></a>`cosPi`

```sml
val cosPi : t -> t
```

`cosPi z` returns `cos (pi * z)`.

### <a name="val-tanpi"></a>`tanPi`

```sml
val tanPi : t -> t
```

`tanPi z` returns `tan (pi * z)`.

### <a name="val-sinc"></a>`sinc`

```sml
val sinc : t -> t
```

`sinc z` returns `sin z / z`.

### <a name="val-sincpi"></a>`sincPi`

```sml
val sincPi : t -> t
```

`sincPi z` returns `sin (pi * z) / (pi * z)`.

### <a name="val-asin"></a>`asin`

```sml
val asin : t -> t
```

`asin z` returns principal complex `arcsin z`.

### <a name="val-acos"></a>`acos`

```sml
val acos : t -> t
```

`acos z` returns principal complex `arccos z`.

### <a name="val-atan"></a>`atan`

```sml
val atan : t -> t
```

`atan z` returns principal complex `arctan z`.

### <a name="val-acot"></a>`acot`

```sml
val acot : t -> t
```

`acot z` returns principal complex `arccot z`.

### <a name="val-sinh"></a>`sinh`

```sml
val sinh : t -> t
```

`sinh z` returns complex `sinh z`.

### <a name="val-cosh"></a>`cosh`

```sml
val cosh : t -> t
```

`cosh z` returns complex `cosh z`.

### <a name="val-tanh"></a>`tanh`

```sml
val tanh : t -> t
```

`tanh z` returns complex `tanh z`.

### <a name="val-coth"></a>`coth`

```sml
val coth : t -> t
```

`coth z` returns complex `coth z`.

### <a name="val-asinh"></a>`asinh`

```sml
val asinh : t -> t
```

`asinh z` returns principal complex `arsinh z`.

### <a name="val-acosh"></a>`acosh`

```sml
val acosh : t -> t
```

`acosh z` returns principal complex `arcosh z`.

### <a name="val-atanh"></a>`atanh`

```sml
val atanh : t -> t
```

`atanh z` returns principal complex `artanh z`.

## Complex special, hypergeometric, theta and Weierstrass elliptic functions

### <a name="val-gamma"></a>`gamma`

```sml
val gamma : t -> t
```

`gamma z` returns complex `Gamma(z)`.

### <a name="val-rgamma"></a>`rgamma`

```sml
val rgamma : t -> t
```

`rgamma z` returns entire complex `1 / Gamma(z)`.

### <a name="val-lgamma"></a>`lgamma`

```sml
val lgamma : t -> t
```

`lgamma z` returns principal complex `ln Gamma(z)`.

### <a name="val-digamma"></a>`digamma`

```sml
val digamma : t -> t
```

`digamma z` returns complex `psi(z)`.

### <a name="val-polygamma"></a>`polygamma`

```sml
val polygamma : int * t -> t
```

`polygamma (n, z)` returns complex `psi^(n)(z)`.

### <a name="val-beta"></a>`beta`

```sml
val beta : t * t -> t
```

`beta (a, b)` returns complex `B(a, b)`.

### <a name="val-risingfactorial"></a>`risingFactorial`

```sml
val risingFactorial : t * int -> t
```

`risingFactorial (z, n)` returns complex Pochhammer `(z)_n`.

### <a name="val-lowergamma"></a>`lowerGamma`

```sml
val lowerGamma : t * t -> t
```

`lowerGamma (s, z)` returns complex `gamma(s, z)`.

### <a name="val-uppergamma"></a>`upperGamma`

```sml
val upperGamma : t * t -> t
```

`upperGamma (s, z)` returns complex `Gamma(s, z)`.

### <a name="val-erf"></a>`erf`

```sml
val erf : t -> t
```

`erf z` returns entire complex `erf z`.

### <a name="val-erfc"></a>`erfc`

```sml
val erfc : t -> t
```

`erfc z` returns complex `erfc z`.

### <a name="val-erfi"></a>`erfi`

```sml
val erfi : t -> t
```

`erfi z` returns complex `erfi z`.

### <a name="val-expinte1"></a>`expIntE1`

```sml
val expIntE1 : t -> t
```

`expIntE1 z` returns complex exponential integral `E_1(z)`.

### <a name="val-expinten"></a>`expIntEn`

```sml
val expIntEn : int * t -> t
```

`expIntEn (n, z)` returns complex exponential integral `E_n(z)`.

### <a name="val-zeta"></a>`zeta`

```sml
val zeta : t -> t
```

`zeta s` returns complex Riemann `zeta(s)`.

### <a name="val-hurwitzzeta"></a>`hurwitzZeta`

```sml
val hurwitzZeta : t * t -> t
```

`hurwitzZeta (s, a)` returns complex Hurwitz `zeta(s, a)`.

### <a name="val-dirichleteta"></a>`dirichletEta`

```sml
val dirichletEta : t -> t
```

`dirichletEta s` returns complex Dirichlet `eta(s)`.

### <a name="val-polylog"></a>`polylog`

```sml
val polylog : t * t -> t
```

`polylog (s, z)` returns principal complex `Li_s(z)`.

### <a name="val-besselj"></a>`besselJ`

```sml
val besselJ : t * t -> t
```

`besselJ (nu, z)` returns complex Bessel `J_nu(z)`.

### <a name="val-bessely"></a>`besselY`

```sml
val besselY : t * t -> t
```

`besselY (nu, z)` returns complex Bessel `Y_nu(z)`.

### <a name="val-besseli"></a>`besselI`

```sml
val besselI : t * t -> t
```

`besselI (nu, z)` returns complex modified Bessel `I_nu(z)`.

### <a name="val-besselk"></a>`besselK`

```sml
val besselK : t * t -> t
```

`besselK (nu, z)` returns complex modified Bessel `K_nu(z)`.

### <a name="val-airyai"></a>`airyAi`

```sml
val airyAi : t -> t
```

`airyAi z` returns complex Airy `Ai(z)`.

### <a name="val-airybi"></a>`airyBi`

```sml
val airyBi : t -> t
```

`airyBi z` returns complex Airy `Bi(z)`.

### <a name="val-airyaiprime"></a>`airyAiPrime`

```sml
val airyAiPrime : t -> t
```

`airyAiPrime z` returns complex Airy `Ai'(z)`.

### <a name="val-airybiprime"></a>`airyBiPrime`

```sml
val airyBiPrime : t -> t
```

`airyBiPrime z` returns complex Airy `Bi'(z)`.

### <a name="val-hypergeom0f1"></a>`hypergeom0F1`

```sml
val hypergeom0F1 : t * t -> t
```

`hypergeom0F1 (b, z)` returns `0F1(; b; z)`.

### <a name="val-hypergeom1f1"></a>`hypergeom1F1`

```sml
val hypergeom1F1 : t * t * t -> t
```

`hypergeom1F1 (a, b, z)` returns Kummer `1F1(a; b; z)`.

### <a name="val-hypergeom2f1"></a>`hypergeom2F1`

```sml
val hypergeom2F1 : t * t * t * t -> t
```

`hypergeom2F1 (a, b, c, z)` returns Gauss `2F1(a, b; c; z)`.

### <a name="val-hypergeompfq"></a>`hypergeomPFQ`

```sml
val hypergeomPFQ : t list * t list * t -> t
```

`hypergeomPFQ (aList, bList, z)` returns generalized `pFq`.

### <a name="val-elliptick"></a>`ellipticK`

```sml
val ellipticK : t -> t
```

`ellipticK m` returns complete elliptic integral `K(m)`.

### <a name="val-elliptice"></a>`ellipticE`

```sml
val ellipticE : t -> t
```

`ellipticE m` returns complete elliptic integral `E(m)`.

### <a name="val-ellipticpi"></a>`ellipticPi`

```sml
val ellipticPi : t * t -> t
```

`ellipticPi (n, m)` returns complete elliptic integral `Pi(n, m)`.

### <a name="val-carlsonrf"></a>`carlsonRF`

```sml
val carlsonRF : t * t * t -> t
```

`carlsonRF (x, y, z)` returns Carlson `R_F(x, y, z)`.

### <a name="val-carlsonrd"></a>`carlsonRD`

```sml
val carlsonRD : t * t * t -> t
```

`carlsonRD (x, y, z)` returns Carlson `R_D(x, y, z)`.

### <a name="val-carlsonrj"></a>`carlsonRJ`

```sml
val carlsonRJ : t * t * t * t -> t
```

`carlsonRJ (x, y, z, p)` returns Carlson `R_J(x, y, z, p)`.

### <a name="val-jacobitheta"></a>`jacobiTheta`

```sml
val jacobiTheta : t * t -> {t1 : t, t2 : t, t3 : t, t4 : t}
```

`jacobiTheta (z, tau)` returns `(theta_1, theta_2, theta_3, theta_4)` at `(z, tau)` (`Im tau > 0`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jacobitheta.t1"></a>`t1` | `t` |  |
| <a name="fld-jacobitheta.t2"></a>`t2` | `t` |  |
| <a name="fld-jacobitheta.t3"></a>`t3` | `t` |  |
| <a name="fld-jacobitheta.t4"></a>`t4` | `t` |  |

### <a name="val-weierstrassinvariants"></a>`weierstrassInvariants`

```sml
val weierstrassInvariants : t -> {g2 : t, g3 : t, delta : t}
```

`weierstrassInvariants tau` returns lattice invariants `(g_2, g_3, Delta)` for `Z + tau * Z`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weierstrassinvariants.g2"></a>`g2` | `t` |  |
| <a name="fld-weierstrassinvariants.g3"></a>`g3` | `t` |  |
| <a name="fld-weierstrassinvariants.delta"></a>`delta` | `t` |  |

### <a name="val-weierstrassp"></a>`weierstrassP`

```sml
val weierstrassP : t * t -> t
```

`weierstrassP (z, tau)` returns Weierstrass elliptic function `wp(z; 1, tau)`.

### <a name="val-weierstrasspprime"></a>`weierstrassPPrime`

```sml
val weierstrassPPrime : t * t -> t
```

`weierstrassPPrime (z, tau)` returns Weierstrass derivative `wp'(z; 1, tau)`.

### <a name="val-weierstrasszeta"></a>`weierstrassZeta`

```sml
val weierstrassZeta : t * t -> t
```

`weierstrassZeta (z, tau)` returns Weierstrass zeta `zeta_W(z; 1, tau)`.

### <a name="val-weierstrasssigma"></a>`weierstrassSigma`

```sml
val weierstrassSigma : t * t -> t
```

`weierstrassSigma (z, tau)` returns Weierstrass sigma `sigma(z; 1, tau)`.

### <a name="val-lambertw"></a>`lambertW`

```sml
val lambertW : int * t -> t
```

`lambertW (branch, z)` returns complex Lambert `W_k(z)`.

---

<sub>Generated by runedoc from lib/math/realinf/complex\_inf\_sig.sml; do not edit.</sub>
