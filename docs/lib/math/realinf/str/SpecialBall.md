# structure SpecialBall

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **SpecialBall**

|  |  |
| --- | --- |
| Signature | [`SPECIAL_BALL`](../sig/SPECIAL_BALL.md) |
| Status | required |
| Members | 122 |
| Tests | not listed |
| Source | [lib/math/realinf/special\_ball.sml](../../../../../lib/math/realinf/special_ball.sml) |

## Synopsis

```sml
structure SpecialBall :> SPECIAL_BALL
```

## Members

What each means is on [`SPECIAL_BALL`](../sig/SPECIAL_BALL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`gamma_mellin_data`](../sig/SPECIAL_BALL.md#type-gamma_mellin_data) | *a type of its own* |
| val | [`airyAiComplex`](../sig/SPECIAL_BALL.md#val-airyaicomplex) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`airyAiPrimeComplex`](../sig/SPECIAL_BALL.md#val-airyaiprimecomplex) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`airyAiPrimeReal`](../sig/SPECIAL_BALL.md#val-airyaiprimereal) | `int -> RealBall.t -> RealBall.t` |
| val | [`airyAiReal`](../sig/SPECIAL_BALL.md#val-airyaireal) | `int -> RealBall.t -> RealBall.t` |
| val | [`airyBiComplex`](../sig/SPECIAL_BALL.md#val-airybicomplex) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`airyBiPrimeComplex`](../sig/SPECIAL_BALL.md#val-airybiprimecomplex) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`airyBiPrimeReal`](../sig/SPECIAL_BALL.md#val-airybiprimereal) | `int -> RealBall.t -> RealBall.t` |
| val | [`airyBiReal`](../sig/SPECIAL_BALL.md#val-airybireal) | `int -> RealBall.t -> RealBall.t` |
| val | [`bernoulli`](../sig/SPECIAL_BALL.md#val-bernoulli) | `int -> int -> RealBall.t` |
| val | [`bernoulliRat`](../sig/SPECIAL_BALL.md#val-bernoullirat) | `int -> Rational.t` |
| val | [`besselH1`](../sig/SPECIAL_BALL.md#val-besselh1) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`besselH2`](../sig/SPECIAL_BALL.md#val-besselh2) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`besselIComplex`](../sig/SPECIAL_BALL.md#val-besselicomplex) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`besselIReal`](../sig/SPECIAL_BALL.md#val-besselireal) | `int -> RealBall.t * RealBall.t -> RealBall.t` |
| val | [`besselJComplex`](../sig/SPECIAL_BALL.md#val-besseljcomplex) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`besselJH`](../sig/SPECIAL_BALL.md#val-besseljh) | `int -> int * ComplexBall.t -> ComplexBall.t` |
| val | [`besselJReal`](../sig/SPECIAL_BALL.md#val-besseljreal) | `int -> RealBall.t * RealBall.t -> RealBall.t` |
| val | [`besselJZero`](../sig/SPECIAL_BALL.md#val-besseljzero) | `int -> RealBall.t * int -> RealBall.t` |
| val | [`besselKComplex`](../sig/SPECIAL_BALL.md#val-besselkcomplex) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`besselKReal`](../sig/SPECIAL_BALL.md#val-besselkreal) | `int -> RealBall.t * RealBall.t -> RealBall.t` |
| val | [`besselYComplex`](../sig/SPECIAL_BALL.md#val-besselycomplex) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`besselYReal`](../sig/SPECIAL_BALL.md#val-besselyreal) | `int -> RealBall.t * RealBall.t -> RealBall.t` |
| val | [`besselYZero`](../sig/SPECIAL_BALL.md#val-besselyzero) | `int -> RealBall.t * int -> RealBall.t` |
| val | [`betaComplex`](../sig/SPECIAL_BALL.md#val-betacomplex) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`betaReal`](../sig/SPECIAL_BALL.md#val-betareal) | `int -> RealBall.t * RealBall.t -> RealBall.t` |
| val | [`binomialReal`](../sig/SPECIAL_BALL.md#val-binomialreal) | `int -> RealBall.t * int -> RealBall.t` |
| val | [`carlsonRD`](../sig/SPECIAL_BALL.md#val-carlsonrd) | `int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`carlsonRF`](../sig/SPECIAL_BALL.md#val-carlsonrf) | `int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`carlsonRJ`](../sig/SPECIAL_BALL.md#val-carlsonrj) | `int -> ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`chebyshevT`](../sig/SPECIAL_BALL.md#val-chebyshevt) | `int -> int * RealBall.t -> RealBall.t` |
| val | [`chebyshevU`](../sig/SPECIAL_BALL.md#val-chebyshevu) | `int -> int * RealBall.t -> RealBall.t` |
| val | [`clausen`](../sig/SPECIAL_BALL.md#val-clausen) | `int -> RealBall.t -> RealBall.t` |
| val | [`cosIntCi`](../sig/SPECIAL_BALL.md#val-cosintci) | `int -> RealBall.t -> RealBall.t` |
| val | [`coshIntChi`](../sig/SPECIAL_BALL.md#val-coshintchi) | `int -> RealBall.t -> RealBall.t` |
| val | [`dedekindEta`](../sig/SPECIAL_BALL.md#val-dedekindeta) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`digammaComplex`](../sig/SPECIAL_BALL.md#val-digammacomplex) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`digammaReal`](../sig/SPECIAL_BALL.md#val-digammareal) | `int -> RealBall.t -> RealBall.t` |
| val | [`dirichletEtaComplex`](../sig/SPECIAL_BALL.md#val-dirichletetacomplex) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`dirichletEtaReal`](../sig/SPECIAL_BALL.md#val-dirichletetareal) | `int -> RealBall.t -> RealBall.t` |
| val | [`ellJacobi`](../sig/SPECIAL_BALL.md#val-elljacobi) | `int -> ComplexBall.t * ComplexBall.t -> {cn : ComplexBall.t, dn : ComplexBall.t, sn : ComplexBall.t}` |
| val | [`ellipticE`](../sig/SPECIAL_BALL.md#val-elliptice) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`ellipticK`](../sig/SPECIAL_BALL.md#val-elliptick) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`ellipticPi`](../sig/SPECIAL_BALL.md#val-ellipticpi) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`erfComplex`](../sig/SPECIAL_BALL.md#val-erfcomplex) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`erfReal`](../sig/SPECIAL_BALL.md#val-erfreal) | `int -> RealBall.t -> RealBall.t` |
| val | [`erfcComplex`](../sig/SPECIAL_BALL.md#val-erfccomplex) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`erfcReal`](../sig/SPECIAL_BALL.md#val-erfcreal) | `int -> RealBall.t -> RealBall.t` |
| val | [`erfcinv`](../sig/SPECIAL_BALL.md#val-erfcinv) | `int -> RealBall.t -> RealBall.t` |
| val | [`erfiComplex`](../sig/SPECIAL_BALL.md#val-erficomplex) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`erfiReal`](../sig/SPECIAL_BALL.md#val-erfireal) | `int -> RealBall.t -> RealBall.t` |
| val | [`erfinv`](../sig/SPECIAL_BALL.md#val-erfinv) | `int -> RealBall.t -> RealBall.t` |
| val | [`expIntE1`](../sig/SPECIAL_BALL.md#val-expinte1) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`expIntEi`](../sig/SPECIAL_BALL.md#val-expintei) | `int -> RealBall.t -> RealBall.t` |
| val | [`expIntEn`](../sig/SPECIAL_BALL.md#val-expinten) | `int -> int * ComplexBall.t -> ComplexBall.t` |
| val | [`factorial`](../sig/SPECIAL_BALL.md#val-factorial) | `int -> int -> RealBall.t` |
| val | [`fresnelC`](../sig/SPECIAL_BALL.md#val-fresnelc) | `int -> RealBall.t -> RealBall.t` |
| val | [`fresnelS`](../sig/SPECIAL_BALL.md#val-fresnels) | `int -> RealBall.t -> RealBall.t` |
| val | [`gammaComplex`](../sig/SPECIAL_BALL.md#val-gammacomplex) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`gammaHalf`](../sig/SPECIAL_BALL.md#val-gammahalf) | `int -> int -> RealBall.t` |
| val | [`gammaMellinInv`](../sig/SPECIAL_BALL.md#val-gammamellininv) | `int -> gamma_mellin_data * ComplexBall.t -> ComplexBall.t` |
| val | [`gammaMellinInvAsymp`](../sig/SPECIAL_BALL.md#val-gammamellininvasymp) | `int -> ComplexBall.t list * ComplexBall.t * int -> ComplexBall.t` |
| val | [`gammaMellinInvInit`](../sig/SPECIAL_BALL.md#val-gammamellininvinit) | `int -> {derivOrder : int, gammaShifts : ComplexBall.t list} -> gamma_mellin_data` |
| val | [`gammaReal`](../sig/SPECIAL_BALL.md#val-gammareal) | `int -> RealBall.t -> RealBall.t` |
| val | [`gegenbauerC`](../sig/SPECIAL_BALL.md#val-gegenbauerc) | `int -> int * RealBall.t * RealBall.t -> RealBall.t` |
| val | [`hermiteH`](../sig/SPECIAL_BALL.md#val-hermiteh) | `int -> int * RealBall.t -> RealBall.t` |
| val | [`hurwitzZetaComplex`](../sig/SPECIAL_BALL.md#val-hurwitzzetacomplex) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`hurwitzZetaReal`](../sig/SPECIAL_BALL.md#val-hurwitzzetareal) | `int -> RealBall.t * RealBall.t -> RealBall.t` |
| val | [`hyperU`](../sig/SPECIAL_BALL.md#val-hyperu) | `int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`hypergeom0F1`](../sig/SPECIAL_BALL.md#val-hypergeom0f1) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`hypergeom1F1`](../sig/SPECIAL_BALL.md#val-hypergeom1f1) | `int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`hypergeom2F1`](../sig/SPECIAL_BALL.md#val-hypergeom2f1) | `int -> ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`hypergeomPFQ`](../sig/SPECIAL_BALL.md#val-hypergeompfq) | `int -> ComplexBall.t list * ComplexBall.t list * ComplexBall.t -> ComplexBall.t` |
| val | [`jacobiP`](../sig/SPECIAL_BALL.md#val-jacobip) | `int -> int * RealBall.t * RealBall.t * RealBall.t -> RealBall.t` |
| val | [`jacobiTheta`](../sig/SPECIAL_BALL.md#val-jacobitheta) | `int -> ComplexBall.t * ComplexBall.t -> {t1 : ComplexBall.t, t2 : ComplexBall.t, t3 : ComplexBall.t, t4 : ComplexBall.t}` |
| val | [`laguerreL`](../sig/SPECIAL_BALL.md#val-laguerrel) | `int -> int * RealBall.t * RealBall.t -> RealBall.t` |
| val | [`lambertWComplex`](../sig/SPECIAL_BALL.md#val-lambertwcomplex) | `int -> int * ComplexBall.t -> ComplexBall.t` |
| val | [`lambertWReal`](../sig/SPECIAL_BALL.md#val-lambertwreal) | `int -> int * RealBall.t -> RealBall.t` |
| val | [`lbetaReal`](../sig/SPECIAL_BALL.md#val-lbetareal) | `int -> RealBall.t * RealBall.t -> RealBall.t` |
| val | [`legendreP`](../sig/SPECIAL_BALL.md#val-legendrep) | `int -> int * RealBall.t -> RealBall.t` |
| val | [`legendreQ`](../sig/SPECIAL_BALL.md#val-legendreq) | `int -> int * RealBall.t -> RealBall.t` |
| val | [`lerchPhi`](../sig/SPECIAL_BALL.md#val-lerchphi) | `int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`lerchZeta`](../sig/SPECIAL_BALL.md#val-lerchzeta) | `int -> RealBall.t * ComplexBall.t * RealBall.t -> ComplexBall.t` |
| val | [`lgammaComplex`](../sig/SPECIAL_BALL.md#val-lgammacomplex) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`lgammaReal`](../sig/SPECIAL_BALL.md#val-lgammareal) | `int -> RealBall.t -> RealBall.t` |
| val | [`logIntLi`](../sig/SPECIAL_BALL.md#val-logintli) | `int -> RealBall.t -> RealBall.t` |
| val | [`lowerGammaComplex`](../sig/SPECIAL_BALL.md#val-lowergammacomplex) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`lowerGammaReal`](../sig/SPECIAL_BALL.md#val-lowergammareal) | `int -> RealBall.t * RealBall.t -> RealBall.t` |
| val | [`mathieuA`](../sig/SPECIAL_BALL.md#val-mathieua) | `int -> int * RealBall.t -> RealBall.t` |
| val | [`mathieuB`](../sig/SPECIAL_BALL.md#val-mathieub) | `int -> int * RealBall.t -> RealBall.t` |
| val | [`mathieuCe`](../sig/SPECIAL_BALL.md#val-mathieuce) | `int -> int * RealBall.t * RealBall.t -> RealBall.t` |
| val | [`mathieuSe`](../sig/SPECIAL_BALL.md#val-mathieuse) | `int -> int * RealBall.t * RealBall.t -> RealBall.t` |
| val | [`polygammaComplex`](../sig/SPECIAL_BALL.md#val-polygammacomplex) | `int -> int * ComplexBall.t -> ComplexBall.t` |
| val | [`polygammaReal`](../sig/SPECIAL_BALL.md#val-polygammareal) | `int -> int * RealBall.t -> RealBall.t` |
| val | [`polylogComplex`](../sig/SPECIAL_BALL.md#val-polylogcomplex) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`polylogMult`](../sig/SPECIAL_BALL.md#val-polylogmult) | `int -> int list * ComplexBall.t list -> ComplexBall.t` |
| val | [`polylogReal`](../sig/SPECIAL_BALL.md#val-polylogreal) | `int -> RealBall.t * RealBall.t -> RealBall.t` |
| val | [`regBetaI`](../sig/SPECIAL_BALL.md#val-regbetai) | `int -> RealBall.t * RealBall.t * RealBall.t -> RealBall.t` |
| val | [`regGammaP`](../sig/SPECIAL_BALL.md#val-reggammap) | `int -> RealBall.t * RealBall.t -> RealBall.t` |
| val | [`regGammaQ`](../sig/SPECIAL_BALL.md#val-reggammaq) | `int -> RealBall.t * RealBall.t -> RealBall.t` |
| val | [`rgammaComplex`](../sig/SPECIAL_BALL.md#val-rgammacomplex) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`rgammaReal`](../sig/SPECIAL_BALL.md#val-rgammareal) | `int -> RealBall.t -> RealBall.t` |
| val | [`risingFactorialComplex`](../sig/SPECIAL_BALL.md#val-risingfactorialcomplex) | `int -> ComplexBall.t * int -> ComplexBall.t` |
| val | [`risingFactorialReal`](../sig/SPECIAL_BALL.md#val-risingfactorialreal) | `int -> RealBall.t * int -> RealBall.t` |
| val | [`rootsOf1`](../sig/SPECIAL_BALL.md#val-rootsof1) | `int -> int -> ComplexBall.t` |
| val | [`sinIntSi`](../sig/SPECIAL_BALL.md#val-sinintsi) | `int -> RealBall.t -> RealBall.t` |
| val | [`sinhIntShi`](../sig/SPECIAL_BALL.md#val-sinhintshi) | `int -> RealBall.t -> RealBall.t` |
| val | [`thetaNull`](../sig/SPECIAL_BALL.md#val-thetanull) | `int -> ComplexBall.t * int -> ComplexBall.t` |
| val | [`upperGammaComplex`](../sig/SPECIAL_BALL.md#val-uppergammacomplex) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`upperGammaReal`](../sig/SPECIAL_BALL.md#val-uppergammareal) | `int -> RealBall.t * RealBall.t -> RealBall.t` |
| val | [`weber`](../sig/SPECIAL_BALL.md#val-weber) | `int -> int * ComplexBall.t -> ComplexBall.t` |
| val | [`weierstrassInvariants`](../sig/SPECIAL_BALL.md#val-weierstrassinvariants) | `int -> ComplexBall.t -> {delta : ComplexBall.t, g2 : ComplexBall.t, g3 : ComplexBall.t}` |
| val | [`weierstrassP`](../sig/SPECIAL_BALL.md#val-weierstrassp) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`weierstrassPPrime`](../sig/SPECIAL_BALL.md#val-weierstrasspprime) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`weierstrassSigma`](../sig/SPECIAL_BALL.md#val-weierstrasssigma) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`weierstrassZeta`](../sig/SPECIAL_BALL.md#val-weierstrasszeta) | `int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t` |
| val | [`zetaComplex`](../sig/SPECIAL_BALL.md#val-zetacomplex) | `int -> ComplexBall.t -> ComplexBall.t` |
| val | [`zetaMult`](../sig/SPECIAL_BALL.md#val-zetamult) | `int -> int list -> RealBall.t` |
| val | [`zetaMultAll`](../sig/SPECIAL_BALL.md#val-zetamultall) | `int -> int -> RealBall.t vector` |
| val | [`zetaMultConvert`](../sig/SPECIAL_BALL.md#val-zetamultconvert) | `int list * int -> int list` |
| val | [`zetaMultDual`](../sig/SPECIAL_BALL.md#val-zetamultdual) | `int list -> int list` |
| val | [`zetaReal`](../sig/SPECIAL_BALL.md#val-zetareal) | `int -> RealBall.t -> RealBall.t` |

---

<sub>Generated by runedoc from lib/math/realinf/special\_ball.sml; do not edit.</sub>
