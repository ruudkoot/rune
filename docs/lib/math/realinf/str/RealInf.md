# structure RealInf

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **RealInf**

|  |  |
| --- | --- |
| Signature | [`REAL_INF`](../sig/REAL_INF.md) |
| Status | required |
| Members | 161 |
| Tests | not listed |
| Source | [lib/math/realinf/real\_inf.sml](../../../../../lib/math/realinf/real_inf.sml) |

## Synopsis

```sml
structure RealInf :> REAL_INF
```

## Members

What each means is on [`REAL_INF`](../sig/REAL_INF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`repl_style`](../sig/REAL_INF.md#type-repl_style) | `StyleAuto` &#124; `StyleFixed` &#124; `StyleSci` &#124; `StyleBall` |
| type | [`t`](../sig/REAL_INF.md#type-t) | *a type of its own* |
| val | [`*`](../sig/REAL_INF.md#val-op-star) | `t * t -> t` |
| val | [`+`](../sig/REAL_INF.md#val-op-plus) | `t * t -> t` |
| val | [`-`](../sig/REAL_INF.md#val-op-minus) | `t * t -> t` |
| val | [`/`](../sig/REAL_INF.md#val-op-slash) | `t * t -> t` |
| exception | [`PrecisionLimit`](../sig/REAL_INF.md#exn-precisionlimit) | `of string` |
| val | [`abs`](../sig/REAL_INF.md#val-abs) | `t -> t` |
| val | [`acos`](../sig/REAL_INF.md#val-acos) | `t -> t` |
| val | [`acosh`](../sig/REAL_INF.md#val-acosh) | `t -> t` |
| val | [`acot`](../sig/REAL_INF.md#val-acot) | `t -> t` |
| val | [`acoth`](../sig/REAL_INF.md#val-acoth) | `t -> t` |
| val | [`acsc`](../sig/REAL_INF.md#val-acsc) | `t -> t` |
| val | [`acsch`](../sig/REAL_INF.md#val-acsch) | `t -> t` |
| val | [`agm`](../sig/REAL_INF.md#val-agm) | `t * t -> t` |
| val | [`airyAi`](../sig/REAL_INF.md#val-airyai) | `t -> t` |
| val | [`airyAiPrime`](../sig/REAL_INF.md#val-airyaiprime) | `t -> t` |
| val | [`airyBi`](../sig/REAL_INF.md#val-airybi) | `t -> t` |
| val | [`airyBiPrime`](../sig/REAL_INF.md#val-airybiprime) | `t -> t` |
| val | [`apartAt`](../sig/REAL_INF.md#val-apartat) | `{maxBits : int} -> t * t -> bool` |
| val | [`apery`](../sig/REAL_INF.md#val-apery) | `t` |
| val | [`approxBall`](../sig/REAL_INF.md#val-approxball) | `int -> t -> RealBall.t` |
| val | [`approxBigFloat`](../sig/REAL_INF.md#val-approxbigfloat) | `int -> t -> BigFloat.t` |
| val | [`asec`](../sig/REAL_INF.md#val-asec) | `t -> t` |
| val | [`asech`](../sig/REAL_INF.md#val-asech) | `t -> t` |
| val | [`asin`](../sig/REAL_INF.md#val-asin) | `t -> t` |
| val | [`asinh`](../sig/REAL_INF.md#val-asinh) | `t -> t` |
| val | [`atan`](../sig/REAL_INF.md#val-atan) | `t -> t` |
| val | [`atan2`](../sig/REAL_INF.md#val-atan2) | `t * t -> t` |
| val | [`atanh`](../sig/REAL_INF.md#val-atanh) | `t -> t` |
| val | [`besselI`](../sig/REAL_INF.md#val-besseli) | `t * t -> t` |
| val | [`besselJ`](../sig/REAL_INF.md#val-besselj) | `t * t -> t` |
| val | [`besselK`](../sig/REAL_INF.md#val-besselk) | `t * t -> t` |
| val | [`besselY`](../sig/REAL_INF.md#val-bessely) | `t * t -> t` |
| val | [`beta`](../sig/REAL_INF.md#val-beta) | `t * t -> t` |
| val | [`binomial`](../sig/REAL_INF.md#val-binomial) | `t * int -> t` |
| val | [`catalan`](../sig/REAL_INF.md#val-catalan) | `t` |
| val | [`cbrt`](../sig/REAL_INF.md#val-cbrt) | `t -> t` |
| val | [`ceilAt`](../sig/REAL_INF.md#val-ceilat) | `{maxBits : int} -> t -> IntInf.int option` |
| val | [`chebyshevT`](../sig/REAL_INF.md#val-chebyshevt) | `int * t -> t` |
| val | [`chebyshevU`](../sig/REAL_INF.md#val-chebyshevu) | `int * t -> t` |
| val | [`clausen`](../sig/REAL_INF.md#val-clausen) | `t -> t` |
| val | [`compareAt`](../sig/REAL_INF.md#val-compareat) | `int -> t * t -> order option` |
| val | [`cos`](../sig/REAL_INF.md#val-cos) | `t -> t` |
| val | [`cosIntCi`](../sig/REAL_INF.md#val-cosintci) | `t -> t` |
| val | [`cosPi`](../sig/REAL_INF.md#val-cospi) | `t -> t` |
| val | [`cosh`](../sig/REAL_INF.md#val-cosh) | `t -> t` |
| val | [`coshIntChi`](../sig/REAL_INF.md#val-coshintchi) | `t -> t` |
| val | [`cot`](../sig/REAL_INF.md#val-cot) | `t -> t` |
| val | [`coth`](../sig/REAL_INF.md#val-coth) | `t -> t` |
| val | [`csc`](../sig/REAL_INF.md#val-csc) | `t -> t` |
| val | [`csch`](../sig/REAL_INF.md#val-csch) | `t -> t` |
| val | [`decideCompare`](../sig/REAL_INF.md#val-decidecompare) | `{maxBits : int} -> t * t -> order option` |
| val | [`decideSign`](../sig/REAL_INF.md#val-decidesign) | `{maxBits : int} -> t -> int option` |
| val | [`digamma`](../sig/REAL_INF.md#val-digamma) | `t -> t` |
| val | [`dirichletEta`](../sig/REAL_INF.md#val-dirichleteta) | `t -> t` |
| val | [`e`](../sig/REAL_INF.md#val-e) | `t` |
| val | [`ellipticE`](../sig/REAL_INF.md#val-elliptice) | `t -> t` |
| val | [`ellipticK`](../sig/REAL_INF.md#val-elliptick) | `t -> t` |
| val | [`erf`](../sig/REAL_INF.md#val-erf) | `t -> t` |
| val | [`erfc`](../sig/REAL_INF.md#val-erfc) | `t -> t` |
| val | [`erfcinv`](../sig/REAL_INF.md#val-erfcinv) | `t -> t` |
| val | [`erfi`](../sig/REAL_INF.md#val-erfi) | `t -> t` |
| val | [`erfinv`](../sig/REAL_INF.md#val-erfinv) | `t -> t` |
| val | [`eulerGamma`](../sig/REAL_INF.md#val-eulergamma) | `t` |
| val | [`exp`](../sig/REAL_INF.md#val-exp) | `t -> t` |
| val | [`exp10`](../sig/REAL_INF.md#val-exp10) | `t -> t` |
| val | [`exp2`](../sig/REAL_INF.md#val-exp2) | `t -> t` |
| val | [`expIntEi`](../sig/REAL_INF.md#val-expintei) | `t -> t` |
| val | [`expm1`](../sig/REAL_INF.md#val-expm1) | `t -> t` |
| val | [`factorial`](../sig/REAL_INF.md#val-factorial) | `int -> t` |
| val | [`floorAt`](../sig/REAL_INF.md#val-floorat) | `{maxBits : int} -> t -> IntInf.int option` |
| val | [`fresnelC`](../sig/REAL_INF.md#val-fresnelc) | `t -> t` |
| val | [`fresnelS`](../sig/REAL_INF.md#val-fresnels) | `t -> t` |
| val | [`fromAdaptive`](../sig/REAL_INF.md#val-fromadaptive) | `(int -> RealBall.t) -> t` |
| val | [`fromBallOracle`](../sig/REAL_INF.md#val-fromballoracle) | `(int -> RealBall.t) -> t` |
| val | [`fromBigFloat`](../sig/REAL_INF.md#val-frombigfloat) | `BigFloat.t -> t` |
| val | [`fromInt`](../sig/REAL_INF.md#val-fromint) | `int -> t` |
| val | [`fromIntInf`](../sig/REAL_INF.md#val-fromintinf) | `IntInf.int -> t` |
| val | [`fromIntegral`](../sig/REAL_INF.md#val-fromintegral) | `(int -> ComplexBall.t -> ComplexBall.t) * t * t -> t` |
| val | [`fromPolyRoot`](../sig/REAL_INF.md#val-frompolyroot) | `Rational.t list * RealBall.t -> t` |
| val | [`fromRational`](../sig/REAL_INF.md#val-fromrational) | `Rational.t -> t` |
| val | [`fromRealExact`](../sig/REAL_INF.md#val-fromrealexact) | `real -> t` |
| val | [`fromString`](../sig/REAL_INF.md#val-fromstring) | `string -> t option` |
| val | [`gamma`](../sig/REAL_INF.md#val-gamma) | `t -> t` |
| val | [`gegenbauerC`](../sig/REAL_INF.md#val-gegenbauerc) | `int * t * t -> t` |
| val | [`glaisher`](../sig/REAL_INF.md#val-glaisher) | `t` |
| val | [`goldenRatio`](../sig/REAL_INF.md#val-goldenratio) | `t` |
| val | [`halfPi`](../sig/REAL_INF.md#val-halfpi) | `t` |
| val | [`hermiteH`](../sig/REAL_INF.md#val-hermiteh) | `int * t -> t` |
| val | [`hurwitzZeta`](../sig/REAL_INF.md#val-hurwitzzeta) | `t * t -> t` |
| val | [`hypot`](../sig/REAL_INF.md#val-hypot) | `t * t -> t` |
| val | [`inv`](../sig/REAL_INF.md#val-inv) | `t -> t` |
| val | [`isExactRational`](../sig/REAL_INF.md#val-isexactrational) | `t -> bool` |
| val | [`jacobiP`](../sig/REAL_INF.md#val-jacobip) | `int * t * t * t -> t` |
| val | [`khinchin`](../sig/REAL_INF.md#val-khinchin) | `t` |
| val | [`laguerreL`](../sig/REAL_INF.md#val-laguerrel) | `int * t * t -> t` |
| val | [`lambertW`](../sig/REAL_INF.md#val-lambertw) | `int * t -> t` |
| val | [`lbeta`](../sig/REAL_INF.md#val-lbeta) | `t * t -> t` |
| val | [`legendreP`](../sig/REAL_INF.md#val-legendrep) | `int * t -> t` |
| val | [`legendreQ`](../sig/REAL_INF.md#val-legendreq) | `int * t -> t` |
| val | [`lgamma`](../sig/REAL_INF.md#val-lgamma) | `t -> t` |
| val | [`ln`](../sig/REAL_INF.md#val-ln) | `t -> t` |
| val | [`ln10`](../sig/REAL_INF.md#val-ln10) | `t` |
| val | [`ln2`](../sig/REAL_INF.md#val-ln2) | `t` |
| val | [`log10`](../sig/REAL_INF.md#val-log10) | `t -> t` |
| val | [`log1p`](../sig/REAL_INF.md#val-log1p) | `t -> t` |
| val | [`log2`](../sig/REAL_INF.md#val-log2) | `t -> t` |
| val | [`logBase`](../sig/REAL_INF.md#val-logbase) | `t * t -> t` |
| val | [`logIntLi`](../sig/REAL_INF.md#val-logintli) | `t -> t` |
| val | [`lowerGamma`](../sig/REAL_INF.md#val-lowergamma) | `t * t -> t` |
| val | [`max`](../sig/REAL_INF.md#val-max) | `t * t -> t` |
| val | [`min`](../sig/REAL_INF.md#val-min) | `t * t -> t` |
| val | [`negOne`](../sig/REAL_INF.md#val-negone) | `t` |
| val | [`one`](../sig/REAL_INF.md#val-one) | `t` |
| val | [`pi`](../sig/REAL_INF.md#val-pi) | `t` |
| val | [`polygamma`](../sig/REAL_INF.md#val-polygamma) | `int * t -> t` |
| val | [`polylog`](../sig/REAL_INF.md#val-polylog) | `t * t -> t` |
| val | [`pow`](../sig/REAL_INF.md#val-pow) | `t * t -> t` |
| val | [`powInt`](../sig/REAL_INF.md#val-powint) | `t * IntInf.int -> t` |
| val | [`pretty`](../sig/REAL_INF.md#val-pretty) | `t -> Compiler.pretty` |
| val | [`regBetaI`](../sig/REAL_INF.md#val-regbetai) | `t * t * t -> t` |
| val | [`regGammaP`](../sig/REAL_INF.md#val-reggammap) | `t * t -> t` |
| val | [`regGammaQ`](../sig/REAL_INF.md#val-reggammaq) | `t * t -> t` |
| val | [`replAscii`](../sig/REAL_INF.md#val-replascii) | `bool ref` |
| val | [`replDigits`](../sig/REAL_INF.md#val-repldigits) | `int ref` |
| val | [`replMaxBits`](../sig/REAL_INF.md#val-replmaxbits) | `int ref` |
| val | [`replStyle`](../sig/REAL_INF.md#val-replstyle) | `repl_style ref` |
| val | [`rgamma`](../sig/REAL_INF.md#val-rgamma) | `t -> t` |
| val | [`risingFactorial`](../sig/REAL_INF.md#val-risingfactorial) | `t * int -> t` |
| val | [`rootN`](../sig/REAL_INF.md#val-rootn) | `int * t -> t` |
| val | [`roundAt`](../sig/REAL_INF.md#val-roundat) | `{maxBits : int} -> t -> IntInf.int option` |
| val | [`sec`](../sig/REAL_INF.md#val-sec) | `t -> t` |
| val | [`sech`](../sig/REAL_INF.md#val-sech) | `t -> t` |
| val | [`signAt`](../sig/REAL_INF.md#val-signat) | `int -> t -> int option` |
| val | [`sin`](../sig/REAL_INF.md#val-sin) | `t -> t` |
| val | [`sinIntSi`](../sig/REAL_INF.md#val-sinintsi) | `t -> t` |
| val | [`sinPi`](../sig/REAL_INF.md#val-sinpi) | `t -> t` |
| val | [`sinc`](../sig/REAL_INF.md#val-sinc) | `t -> t` |
| val | [`sincPi`](../sig/REAL_INF.md#val-sincpi) | `t -> t` |
| val | [`sinh`](../sig/REAL_INF.md#val-sinh) | `t -> t` |
| val | [`sinhIntShi`](../sig/REAL_INF.md#val-sinhintshi) | `t -> t` |
| val | [`sqr`](../sig/REAL_INF.md#val-sqr) | `t -> t` |
| val | [`sqrt`](../sig/REAL_INF.md#val-sqrt) | `t -> t` |
| val | [`sqrt2`](../sig/REAL_INF.md#val-sqrt2) | `t` |
| val | [`tan`](../sig/REAL_INF.md#val-tan) | `t -> t` |
| val | [`tanPi`](../sig/REAL_INF.md#val-tanpi) | `t -> t` |
| val | [`tanh`](../sig/REAL_INF.md#val-tanh) | `t -> t` |
| val | [`tau`](../sig/REAL_INF.md#val-tau) | `t` |
| val | [`toBallString`](../sig/REAL_INF.md#val-toballstring) | `{digits : int, prec : int} -> t -> string` |
| val | [`toDecimalFixed`](../sig/REAL_INF.md#val-todecimalfixed) | `{digits : int, maxBits : int} -> t -> string` |
| val | [`toDecimalSci`](../sig/REAL_INF.md#val-todecimalsci) | `{maxBits : int, sigDigits : int} -> t -> string` |
| val | [`toRationalExact`](../sig/REAL_INF.md#val-torationalexact) | `t -> Rational.t option` |
| val | [`toReal`](../sig/REAL_INF.md#val-toreal) | `t -> real` |
| val | [`toReplString`](../sig/REAL_INF.md#val-toreplstring) | `t -> string` |
| val | [`toStringAt`](../sig/REAL_INF.md#val-tostringat) | `int * t -> string` |
| val | [`truncAt`](../sig/REAL_INF.md#val-truncat) | `{maxBits : int} -> t -> IntInf.int option` |
| val | [`upperGamma`](../sig/REAL_INF.md#val-uppergamma) | `t * t -> t` |
| val | [`zero`](../sig/REAL_INF.md#val-zero) | `t` |
| val | [`zeta`](../sig/REAL_INF.md#val-zeta) | `t -> t` |
| val | [`~`](../sig/REAL_INF.md#val-op-tilde) | `t -> t` |

---

<sub>Generated by runedoc from lib/math/realinf/real\_inf.sml; do not edit.</sub>
