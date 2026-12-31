# structure Special

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Special**

|  |  |
| --- | --- |
| Signature | [`SPECIAL`](../sig/SPECIAL.md) |
| Status | required |
| Members | 135 |
| Tests | not listed |
| Source | [lib/math/float/special.sml](../../../../../lib/math/float/special.sml) |

## Synopsis

```sml
structure Special :> SPECIAL
```

## Members

What each means is on [`SPECIAL`](../sig/SPECIAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`airyAi`](../sig/SPECIAL.md#val-airyai) | `real -> real` |
| val | [`airyAiPrime`](../sig/SPECIAL.md#val-airyaiprime) | `real -> real` |
| val | [`airyAiPrimeE`](../sig/SPECIAL.md#val-airyaiprimee) | `real -> real` |
| val | [`airyAie`](../sig/SPECIAL.md#val-airyaie) | `real -> real` |
| val | [`airyBi`](../sig/SPECIAL.md#val-airybi) | `real -> real` |
| val | [`airyBiPrime`](../sig/SPECIAL.md#val-airybiprime) | `real -> real` |
| val | [`airyBiPrimeE`](../sig/SPECIAL.md#val-airybiprimee) | `real -> real` |
| val | [`airyBie`](../sig/SPECIAL.md#val-airybie) | `real -> real` |
| val | [`assocLegendreP`](../sig/SPECIAL.md#val-assoclegendrep) | `int * int * real -> real` |
| val | [`besselI`](../sig/SPECIAL.md#val-besseli) | `real * real -> real` |
| val | [`besselI0`](../sig/SPECIAL.md#val-besseli0) | `real -> real` |
| val | [`besselIe`](../sig/SPECIAL.md#val-besselie) | `real * real -> real` |
| val | [`besselJ`](../sig/SPECIAL.md#val-besselj) | `real * real -> real` |
| val | [`besselJ0`](../sig/SPECIAL.md#val-besselj0) | `real -> real` |
| val | [`besselJ1`](../sig/SPECIAL.md#val-besselj1) | `real -> real` |
| val | [`besselJZero`](../sig/SPECIAL.md#val-besseljzero) | `real * int -> real` |
| val | [`besselJe`](../sig/SPECIAL.md#val-besselje) | `real * real -> real` |
| val | [`besselJn`](../sig/SPECIAL.md#val-besseljn) | `int * real -> real` |
| val | [`besselK`](../sig/SPECIAL.md#val-besselk) | `real * real -> real` |
| val | [`besselKe`](../sig/SPECIAL.md#val-besselke) | `real * real -> real` |
| val | [`besselY`](../sig/SPECIAL.md#val-bessely) | `real * real -> real` |
| val | [`besselY0`](../sig/SPECIAL.md#val-bessely0) | `real -> real` |
| val | [`besselY1`](../sig/SPECIAL.md#val-bessely1) | `real -> real` |
| val | [`besselYZero`](../sig/SPECIAL.md#val-besselyzero) | `real * int -> real` |
| val | [`besselYe`](../sig/SPECIAL.md#val-besselye) | `real * real -> real` |
| val | [`besselYn`](../sig/SPECIAL.md#val-besselyn) | `int * real -> real` |
| val | [`beta`](../sig/SPECIAL.md#val-beta) | `real * real -> real` |
| val | [`cAiryAi`](../sig/SPECIAL.md#val-cairyai) | `{im : real, re : real} -> {im : real, re : real}` |
| val | [`cAiryAiPrime`](../sig/SPECIAL.md#val-cairyaiprime) | `{im : real, re : real} -> {im : real, re : real}` |
| val | [`cAiryAiPrimeE`](../sig/SPECIAL.md#val-cairyaiprimee) | `{im : real, re : real} -> {im : real, re : real}` |
| val | [`cAiryAie`](../sig/SPECIAL.md#val-cairyaie) | `{im : real, re : real} -> {im : real, re : real}` |
| val | [`cAiryBi`](../sig/SPECIAL.md#val-cairybi) | `{im : real, re : real} -> {im : real, re : real}` |
| val | [`cAiryBiPrime`](../sig/SPECIAL.md#val-cairybiprime) | `{im : real, re : real} -> {im : real, re : real}` |
| val | [`cAiryBiPrimeE`](../sig/SPECIAL.md#val-cairybiprimee) | `{im : real, re : real} -> {im : real, re : real}` |
| val | [`cAiryBie`](../sig/SPECIAL.md#val-cairybie) | `{im : real, re : real} -> {im : real, re : real}` |
| val | [`cBesselI`](../sig/SPECIAL.md#val-cbesseli) | `real * {im : real, re : real} -> {im : real, re : real}` |
| val | [`cBesselIe`](../sig/SPECIAL.md#val-cbesselie) | `real * {im : real, re : real} -> {im : real, re : real}` |
| val | [`cBesselJ`](../sig/SPECIAL.md#val-cbesselj) | `real * {im : real, re : real} -> {im : real, re : real}` |
| val | [`cBesselJe`](../sig/SPECIAL.md#val-cbesselje) | `real * {im : real, re : real} -> {im : real, re : real}` |
| val | [`cBesselK`](../sig/SPECIAL.md#val-cbesselk) | `real * {im : real, re : real} -> {im : real, re : real}` |
| val | [`cBesselKe`](../sig/SPECIAL.md#val-cbesselke) | `real * {im : real, re : real} -> {im : real, re : real}` |
| val | [`cBesselY`](../sig/SPECIAL.md#val-cbessely) | `real * {im : real, re : real} -> {im : real, re : real}` |
| val | [`cBesselYe`](../sig/SPECIAL.md#val-cbesselye) | `real * {im : real, re : real} -> {im : real, re : real}` |
| val | [`cHyp2f1`](../sig/SPECIAL.md#val-chyp2f1) | `{im : real, re : real} * {im : real, re : real} * {im : real, re : real} * {im : real, re : real} -> {im : real, re : real}` |
| val | [`carlsonRc`](../sig/SPECIAL.md#val-carlsonrc) | `real * real -> real` |
| val | [`carlsonRd`](../sig/SPECIAL.md#val-carlsonrd) | `real * real * real -> real` |
| val | [`carlsonRf`](../sig/SPECIAL.md#val-carlsonrf) | `real * real * real -> real` |
| val | [`carlsonRj`](../sig/SPECIAL.md#val-carlsonrj) | `real * real * real * real -> real` |
| val | [`cbrt`](../sig/SPECIAL.md#val-cbrt) | `real -> real` |
| val | [`chebyshevT`](../sig/SPECIAL.md#val-chebyshevt) | `int * real -> real` |
| val | [`chebyshevU`](../sig/SPECIAL.md#val-chebyshevu) | `int * real -> real` |
| val | [`clgamma`](../sig/SPECIAL.md#val-clgamma) | `{im : real, re : real} -> {im : real, re : real}` |
| val | [`cosIntCi`](../sig/SPECIAL.md#val-cosintci) | `real -> real` |
| val | [`cosPi`](../sig/SPECIAL.md#val-cospi) | `real -> real` |
| val | [`coshIntChi`](../sig/SPECIAL.md#val-coshintchi) | `real -> real` |
| val | [`dawson`](../sig/SPECIAL.md#val-dawson) | `real -> real` |
| val | [`digamma`](../sig/SPECIAL.md#val-digamma) | `real -> real` |
| val | [`dilog`](../sig/SPECIAL.md#val-dilog) | `real -> real` |
| val | [`ellipE`](../sig/SPECIAL.md#val-ellipe) | `real -> real` |
| val | [`ellipEInc`](../sig/SPECIAL.md#val-ellipeinc) | `real * real -> real` |
| val | [`ellipF`](../sig/SPECIAL.md#val-ellipf) | `real * real -> real` |
| val | [`ellipK`](../sig/SPECIAL.md#val-ellipk) | `real -> real` |
| val | [`ellipPi`](../sig/SPECIAL.md#val-ellippi) | `real * real * real -> real` |
| val | [`erf`](../sig/SPECIAL.md#val-erf) | `real -> real` |
| val | [`erfc`](../sig/SPECIAL.md#val-erfc) | `real -> real` |
| val | [`erfcinv`](../sig/SPECIAL.md#val-erfcinv) | `real -> real` |
| val | [`erfcx`](../sig/SPECIAL.md#val-erfcx) | `real -> real` |
| val | [`erfi`](../sig/SPECIAL.md#val-erfi) | `real -> real` |
| val | [`erfinv`](../sig/SPECIAL.md#val-erfinv) | `real -> real` |
| val | [`expIntE1`](../sig/SPECIAL.md#val-expinte1) | `real -> real` |
| val | [`expIntEi`](../sig/SPECIAL.md#val-expintei) | `real -> real` |
| val | [`expIntEn`](../sig/SPECIAL.md#val-expinten) | `int * real -> real` |
| val | [`expit`](../sig/SPECIAL.md#val-expit) | `real -> real` |
| val | [`expm1`](../sig/SPECIAL.md#val-expm1) | `real -> real` |
| val | [`faddeeva`](../sig/SPECIAL.md#val-faddeeva) | `{im : real, re : real} -> {im : real, re : real}` |
| val | [`fresnelC`](../sig/SPECIAL.md#val-fresnelc) | `real -> real` |
| val | [`fresnelS`](../sig/SPECIAL.md#val-fresnels) | `real -> real` |
| val | [`gamma`](../sig/SPECIAL.md#val-gamma) | `real -> real` |
| val | [`hankelH1`](../sig/SPECIAL.md#val-hankelh1) | `real * {im : real, re : real} -> {im : real, re : real}` |
| val | [`hankelH1e`](../sig/SPECIAL.md#val-hankelh1e) | `real * {im : real, re : real} -> {im : real, re : real}` |
| val | [`hankelH2`](../sig/SPECIAL.md#val-hankelh2) | `real * {im : real, re : real} -> {im : real, re : real}` |
| val | [`hankelH2e`](../sig/SPECIAL.md#val-hankelh2e) | `real * {im : real, re : real} -> {im : real, re : real}` |
| val | [`hermiteH`](../sig/SPECIAL.md#val-hermiteh) | `int * real -> real` |
| val | [`hurwitzZeta`](../sig/SPECIAL.md#val-hurwitzzeta) | `real * real -> real` |
| val | [`hyp1f1`](../sig/SPECIAL.md#val-hyp1f1) | `real * real * real -> real` |
| val | [`hyp2f1`](../sig/SPECIAL.md#val-hyp2f1) | `real * real * real * real -> real` |
| val | [`hypU`](../sig/SPECIAL.md#val-hypu) | `real * real * real -> real` |
| val | [`hypot`](../sig/SPECIAL.md#val-hypot) | `real * real -> real` |
| val | [`jacobiEllip`](../sig/SPECIAL.md#val-jacobiellip) | `real * real -> {cn : real, dn : real, ph : real, sn : real}` |
| val | [`jacobiP`](../sig/SPECIAL.md#val-jacobip) | `int * real * real * real -> real` |
| val | [`kelvinBei`](../sig/SPECIAL.md#val-kelvinbei) | `real -> real` |
| val | [`kelvinBer`](../sig/SPECIAL.md#val-kelvinber) | `real -> real` |
| val | [`kelvinKei`](../sig/SPECIAL.md#val-kelvinkei) | `real -> real` |
| val | [`kelvinKer`](../sig/SPECIAL.md#val-kelvinker) | `real -> real` |
| val | [`laguerreL`](../sig/SPECIAL.md#val-laguerrel) | `int * real * real -> real` |
| val | [`lambertW0`](../sig/SPECIAL.md#val-lambertw0) | `real -> real` |
| val | [`lambertWComplex`](../sig/SPECIAL.md#val-lambertwcomplex) | `int * {im : real, re : real} -> {im : real, re : real}` |
| val | [`lambertWm1`](../sig/SPECIAL.md#val-lambertwm1) | `real -> real` |
| val | [`lbeta`](../sig/SPECIAL.md#val-lbeta) | `real * real -> real` |
| val | [`legendreP`](../sig/SPECIAL.md#val-legendrep) | `int * real -> real` |
| val | [`lgamma`](../sig/SPECIAL.md#val-lgamma) | `real -> real` |
| val | [`log1mexp`](../sig/SPECIAL.md#val-log1mexp) | `real -> real` |
| val | [`log1p`](../sig/SPECIAL.md#val-log1p) | `real -> real` |
| val | [`log1pexp`](../sig/SPECIAL.md#val-log1pexp) | `real -> real` |
| val | [`logIntLi`](../sig/SPECIAL.md#val-logintli) | `real -> real` |
| val | [`logNdtr`](../sig/SPECIAL.md#val-logndtr) | `real -> real` |
| val | [`logit`](../sig/SPECIAL.md#val-logit) | `real -> real` |
| val | [`mathieuA`](../sig/SPECIAL.md#val-mathieua) | `int * real -> real` |
| val | [`mathieuB`](../sig/SPECIAL.md#val-mathieub) | `int * real -> real` |
| val | [`mathieuCe`](../sig/SPECIAL.md#val-mathieuce) | `int * real * real -> real` |
| val | [`mathieuMc`](../sig/SPECIAL.md#val-mathieumc) | `int * int * real * real -> real` |
| val | [`mathieuMs`](../sig/SPECIAL.md#val-mathieums) | `int * int * real * real -> real` |
| val | [`mathieuSe`](../sig/SPECIAL.md#val-mathieuse) | `int * real * real -> real` |
| val | [`owensT`](../sig/SPECIAL.md#val-owenst) | `real * real -> real` |
| val | [`polygamma`](../sig/SPECIAL.md#val-polygamma) | `int * real -> real` |
| val | [`regBetaI`](../sig/SPECIAL.md#val-regbetai) | `real * real * real -> real` |
| val | [`regBetaIInv`](../sig/SPECIAL.md#val-regbetaiinv) | `real * real * real -> real` |
| val | [`regGammaP`](../sig/SPECIAL.md#val-reggammap) | `real * real -> real` |
| val | [`regGammaPInv`](../sig/SPECIAL.md#val-reggammapinv) | `real * real -> real` |
| val | [`regGammaQ`](../sig/SPECIAL.md#val-reggammaq) | `real * real -> real` |
| val | [`regGammaQInv`](../sig/SPECIAL.md#val-reggammaqinv) | `real * real -> real` |
| val | [`riemannZeta`](../sig/SPECIAL.md#val-riemannzeta) | `real -> real` |
| val | [`sinIntSi`](../sig/SPECIAL.md#val-sinintsi) | `real -> real` |
| val | [`sinPi`](../sig/SPECIAL.md#val-sinpi) | `real -> real` |
| val | [`sinc`](../sig/SPECIAL.md#val-sinc) | `real -> real` |
| val | [`sincPi`](../sig/SPECIAL.md#val-sincpi) | `real -> real` |
| val | [`sinhIntShi`](../sig/SPECIAL.md#val-sinhintshi) | `real -> real` |
| val | [`sphBesselI`](../sig/SPECIAL.md#val-sphbesseli) | `int * real -> real` |
| val | [`sphBesselJ`](../sig/SPECIAL.md#val-sphbesselj) | `int * real -> real` |
| val | [`sphBesselK`](../sig/SPECIAL.md#val-sphbesselk) | `int * real -> real` |
| val | [`sphBesselY`](../sig/SPECIAL.md#val-sphbessely) | `int * real -> real` |
| val | [`sphericalHarmonic`](../sig/SPECIAL.md#val-sphericalharmonic) | `int * int * real * real -> {im : real, re : real}` |
| val | [`struveH`](../sig/SPECIAL.md#val-struveh) | `real * real -> real` |
| val | [`struveL`](../sig/SPECIAL.md#val-struvel) | `real * real -> real` |
| val | [`trigamma`](../sig/SPECIAL.md#val-trigamma) | `real -> real` |

---

<sub>Generated by runedoc from lib/math/float/special.sml; do not edit.</sub>
