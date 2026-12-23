# structure ComplexInf

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **ComplexInf**

|  |  |
| --- | --- |
| Signature | [`COMPLEX_INF`](../sig/COMPLEX_INF.md) |
| Status | required |
| Members | 115 |
| Tests | not listed |
| Source | [lib/math/realinf/complex\_inf.sml](../../../../../lib/math/realinf/complex_inf.sml) |

## Synopsis

```sml
structure ComplexInf :> COMPLEX_INF
```

## Members

What each means is on [`COMPLEX_INF`](../sig/COMPLEX_INF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`t`](../sig/COMPLEX_INF.md#type-t) | *a type of its own* |
| val | [`*`](../sig/COMPLEX_INF.md#val-op-star) | `t * t -> t` |
| val | [`+`](../sig/COMPLEX_INF.md#val-op-plus) | `t * t -> t` |
| val | [`-`](../sig/COMPLEX_INF.md#val-op-minus) | `t * t -> t` |
| val | [`/`](../sig/COMPLEX_INF.md#val-op-slash) | `t * t -> t` |
| val | [`abs`](../sig/COMPLEX_INF.md#val-abs) | `t -> RealInf.t` |
| val | [`absSq`](../sig/COMPLEX_INF.md#val-abssq) | `t -> RealInf.t` |
| val | [`acos`](../sig/COMPLEX_INF.md#val-acos) | `t -> t` |
| val | [`acosh`](../sig/COMPLEX_INF.md#val-acosh) | `t -> t` |
| val | [`acot`](../sig/COMPLEX_INF.md#val-acot) | `t -> t` |
| val | [`agm`](../sig/COMPLEX_INF.md#val-agm) | `t * t -> t` |
| val | [`airyAi`](../sig/COMPLEX_INF.md#val-airyai) | `t -> t` |
| val | [`airyAiPrime`](../sig/COMPLEX_INF.md#val-airyaiprime) | `t -> t` |
| val | [`airyBi`](../sig/COMPLEX_INF.md#val-airybi) | `t -> t` |
| val | [`airyBiPrime`](../sig/COMPLEX_INF.md#val-airybiprime) | `t -> t` |
| val | [`apartAt`](../sig/COMPLEX_INF.md#val-apartat) | `{maxBits : int} -> t * t -> bool` |
| val | [`approxBall`](../sig/COMPLEX_INF.md#val-approxball) | `int -> t -> ComplexBall.t` |
| val | [`arg`](../sig/COMPLEX_INF.md#val-arg) | `t -> RealInf.t` |
| val | [`asin`](../sig/COMPLEX_INF.md#val-asin) | `t -> t` |
| val | [`asinh`](../sig/COMPLEX_INF.md#val-asinh) | `t -> t` |
| val | [`atan`](../sig/COMPLEX_INF.md#val-atan) | `t -> t` |
| val | [`atanh`](../sig/COMPLEX_INF.md#val-atanh) | `t -> t` |
| val | [`besselI`](../sig/COMPLEX_INF.md#val-besseli) | `t * t -> t` |
| val | [`besselJ`](../sig/COMPLEX_INF.md#val-besselj) | `t * t -> t` |
| val | [`besselK`](../sig/COMPLEX_INF.md#val-besselk) | `t * t -> t` |
| val | [`besselY`](../sig/COMPLEX_INF.md#val-bessely) | `t * t -> t` |
| val | [`beta`](../sig/COMPLEX_INF.md#val-beta) | `t * t -> t` |
| val | [`carlsonRD`](../sig/COMPLEX_INF.md#val-carlsonrd) | `t * t * t -> t` |
| val | [`carlsonRF`](../sig/COMPLEX_INF.md#val-carlsonrf) | `t * t * t -> t` |
| val | [`carlsonRJ`](../sig/COMPLEX_INF.md#val-carlsonrj) | `t * t * t * t -> t` |
| val | [`conj`](../sig/COMPLEX_INF.md#val-conj) | `t -> t` |
| val | [`cos`](../sig/COMPLEX_INF.md#val-cos) | `t -> t` |
| val | [`cosPi`](../sig/COMPLEX_INF.md#val-cospi) | `t -> t` |
| val | [`cosh`](../sig/COMPLEX_INF.md#val-cosh) | `t -> t` |
| val | [`cot`](../sig/COMPLEX_INF.md#val-cot) | `t -> t` |
| val | [`coth`](../sig/COMPLEX_INF.md#val-coth) | `t -> t` |
| val | [`csc`](../sig/COMPLEX_INF.md#val-csc) | `t -> t` |
| val | [`decideZero`](../sig/COMPLEX_INF.md#val-decidezero) | `{maxBits : int} -> t -> bool option` |
| val | [`digamma`](../sig/COMPLEX_INF.md#val-digamma) | `t -> t` |
| val | [`dirichletEta`](../sig/COMPLEX_INF.md#val-dirichleteta) | `t -> t` |
| val | [`ellipticE`](../sig/COMPLEX_INF.md#val-elliptice) | `t -> t` |
| val | [`ellipticK`](../sig/COMPLEX_INF.md#val-elliptick) | `t -> t` |
| val | [`ellipticPi`](../sig/COMPLEX_INF.md#val-ellipticpi) | `t * t -> t` |
| val | [`erf`](../sig/COMPLEX_INF.md#val-erf) | `t -> t` |
| val | [`erfc`](../sig/COMPLEX_INF.md#val-erfc) | `t -> t` |
| val | [`erfi`](../sig/COMPLEX_INF.md#val-erfi) | `t -> t` |
| val | [`exp`](../sig/COMPLEX_INF.md#val-exp) | `t -> t` |
| val | [`expIntE1`](../sig/COMPLEX_INF.md#val-expinte1) | `t -> t` |
| val | [`expIntEn`](../sig/COMPLEX_INF.md#val-expinten) | `int * t -> t` |
| val | [`expPiI`](../sig/COMPLEX_INF.md#val-exppii) | `t -> t` |
| val | [`expm1`](../sig/COMPLEX_INF.md#val-expm1) | `t -> t` |
| val | [`fromAdaptive`](../sig/COMPLEX_INF.md#val-fromadaptive) | `(int -> ComplexBall.t) -> t` |
| val | [`fromBallOracle`](../sig/COMPLEX_INF.md#val-fromballoracle) | `(int -> ComplexBall.t) -> t` |
| val | [`fromInt`](../sig/COMPLEX_INF.md#val-fromint) | `int -> t` |
| val | [`fromIntInf`](../sig/COMPLEX_INF.md#val-fromintinf) | `IntInf.int -> t` |
| val | [`fromIntegral`](../sig/COMPLEX_INF.md#val-fromintegral) | `(int -> ComplexBall.t -> ComplexBall.t) * t * t -> t` |
| val | [`fromPolyRoot`](../sig/COMPLEX_INF.md#val-frompolyroot) | `Rational.t list * ComplexBall.t -> t` |
| val | [`fromRational`](../sig/COMPLEX_INF.md#val-fromrational) | `Rational.t -> t` |
| val | [`fromRationalPair`](../sig/COMPLEX_INF.md#val-fromrationalpair) | `Rational.t * Rational.t -> t` |
| val | [`fromRealInf`](../sig/COMPLEX_INF.md#val-fromrealinf) | `RealInf.t -> t` |
| val | [`fromString`](../sig/COMPLEX_INF.md#val-fromstring) | `string -> t option` |
| val | [`gamma`](../sig/COMPLEX_INF.md#val-gamma) | `t -> t` |
| val | [`hurwitzZeta`](../sig/COMPLEX_INF.md#val-hurwitzzeta) | `t * t -> t` |
| val | [`hypergeom0F1`](../sig/COMPLEX_INF.md#val-hypergeom0f1) | `t * t -> t` |
| val | [`hypergeom1F1`](../sig/COMPLEX_INF.md#val-hypergeom1f1) | `t * t * t -> t` |
| val | [`hypergeom2F1`](../sig/COMPLEX_INF.md#val-hypergeom2f1) | `t * t * t * t -> t` |
| val | [`hypergeomPFQ`](../sig/COMPLEX_INF.md#val-hypergeompfq) | `t list * t list * t -> t` |
| val | [`i`](../sig/COMPLEX_INF.md#val-i) | `t` |
| val | [`im`](../sig/COMPLEX_INF.md#val-im) | `t -> RealInf.t` |
| val | [`inv`](../sig/COMPLEX_INF.md#val-inv) | `t -> t` |
| val | [`isExactGaussianRat`](../sig/COMPLEX_INF.md#val-isexactgaussianrat) | `t -> bool` |
| val | [`jacobiTheta`](../sig/COMPLEX_INF.md#val-jacobitheta) | `t * t -> {t1 : t, t2 : t, t3 : t, t4 : t}` |
| val | [`lambertW`](../sig/COMPLEX_INF.md#val-lambertw) | `int * t -> t` |
| val | [`lgamma`](../sig/COMPLEX_INF.md#val-lgamma) | `t -> t` |
| val | [`ln`](../sig/COMPLEX_INF.md#val-ln) | `t -> t` |
| val | [`log1p`](../sig/COMPLEX_INF.md#val-log1p) | `t -> t` |
| val | [`lowerGamma`](../sig/COMPLEX_INF.md#val-lowergamma) | `t * t -> t` |
| val | [`one`](../sig/COMPLEX_INF.md#val-one) | `t` |
| val | [`polar`](../sig/COMPLEX_INF.md#val-polar) | `RealInf.t * RealInf.t -> t` |
| val | [`polygamma`](../sig/COMPLEX_INF.md#val-polygamma) | `int * t -> t` |
| val | [`polylog`](../sig/COMPLEX_INF.md#val-polylog) | `t * t -> t` |
| val | [`pow`](../sig/COMPLEX_INF.md#val-pow) | `t * t -> t` |
| val | [`powInt`](../sig/COMPLEX_INF.md#val-powint) | `t * IntInf.int -> t` |
| val | [`pretty`](../sig/COMPLEX_INF.md#val-pretty) | `t -> Compiler.pretty` |
| val | [`re`](../sig/COMPLEX_INF.md#val-re) | `t -> RealInf.t` |
| val | [`rect`](../sig/COMPLEX_INF.md#val-rect) | `RealInf.t * RealInf.t -> t` |
| val | [`rgamma`](../sig/COMPLEX_INF.md#val-rgamma) | `t -> t` |
| val | [`risingFactorial`](../sig/COMPLEX_INF.md#val-risingfactorial) | `t * int -> t` |
| val | [`scale`](../sig/COMPLEX_INF.md#val-scale) | `RealInf.t * t -> t` |
| val | [`sec`](../sig/COMPLEX_INF.md#val-sec) | `t -> t` |
| val | [`sin`](../sig/COMPLEX_INF.md#val-sin) | `t -> t` |
| val | [`sinPi`](../sig/COMPLEX_INF.md#val-sinpi) | `t -> t` |
| val | [`sinc`](../sig/COMPLEX_INF.md#val-sinc) | `t -> t` |
| val | [`sincPi`](../sig/COMPLEX_INF.md#val-sincpi) | `t -> t` |
| val | [`sinh`](../sig/COMPLEX_INF.md#val-sinh) | `t -> t` |
| val | [`sqr`](../sig/COMPLEX_INF.md#val-sqr) | `t -> t` |
| val | [`sqrt`](../sig/COMPLEX_INF.md#val-sqrt) | `t -> t` |
| val | [`tan`](../sig/COMPLEX_INF.md#val-tan) | `t -> t` |
| val | [`tanPi`](../sig/COMPLEX_INF.md#val-tanpi) | `t -> t` |
| val | [`tanh`](../sig/COMPLEX_INF.md#val-tanh) | `t -> t` |
| val | [`toBallString`](../sig/COMPLEX_INF.md#val-toballstring) | `{digits : int, prec : int} -> t -> string` |
| val | [`toDecimalFixed`](../sig/COMPLEX_INF.md#val-todecimalfixed) | `{digits : int, maxBits : int} -> t -> string` |
| val | [`toDecimalSci`](../sig/COMPLEX_INF.md#val-todecimalsci) | `{maxBits : int, sigDigits : int} -> t -> string` |
| val | [`toGaussianRatExact`](../sig/COMPLEX_INF.md#val-togaussianratexact) | `t -> (Rational.t * Rational.t) option` |
| val | [`toReplString`](../sig/COMPLEX_INF.md#val-toreplstring) | `t -> string` |
| val | [`toStringAt`](../sig/COMPLEX_INF.md#val-tostringat) | `int * t -> string` |
| val | [`upperGamma`](../sig/COMPLEX_INF.md#val-uppergamma) | `t * t -> t` |
| val | [`weierstrassInvariants`](../sig/COMPLEX_INF.md#val-weierstrassinvariants) | `t -> {delta : t, g2 : t, g3 : t}` |
| val | [`weierstrassP`](../sig/COMPLEX_INF.md#val-weierstrassp) | `t * t -> t` |
| val | [`weierstrassPPrime`](../sig/COMPLEX_INF.md#val-weierstrasspprime) | `t * t -> t` |
| val | [`weierstrassSigma`](../sig/COMPLEX_INF.md#val-weierstrasssigma) | `t * t -> t` |
| val | [`weierstrassZeta`](../sig/COMPLEX_INF.md#val-weierstrasszeta) | `t * t -> t` |
| val | [`zero`](../sig/COMPLEX_INF.md#val-zero) | `t` |
| val | [`zeta`](../sig/COMPLEX_INF.md#val-zeta) | `t -> t` |
| val | [`~`](../sig/COMPLEX_INF.md#val-op-tilde) | `t -> t` |

---

<sub>Generated by runedoc from lib/math/realinf/complex\_inf.sml; do not edit.</sub>
