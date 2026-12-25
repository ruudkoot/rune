# structure BallAnalysis

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **BallAnalysis**

|  |  |
| --- | --- |
| Signature | [`BALL_ANALYSIS`](../sig/BALL_ANALYSIS.md) |
| Status | required |
| Members | 46 |
| Tests | not listed |
| Source | [lib/math/realinf/ball\_analysis.sml](../../../../../lib/math/realinf/ball_analysis.sml) |

## Synopsis

```sml
structure BallAnalysis :> BALL_ANALYSIS
```

## Members

What each means is on [`BALL_ANALYSIS`](../sig/BALL_ANALYSIS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`approx`](../sig/BALL_ANALYSIS.md#type-approx) | `{rigor : MathError.rigor, value : 'a}` |
| type | [`cf_tab`](../sig/BALL_ANALYSIS.md#type-cf_tab) | *a type of its own* |
| datatype | [`endpoint`](../sig/BALL_ANALYSIS.md#type-endpoint) | `Finite` &#124; `PosInf` &#124; `NegInf` &#124; `SingFinite` &#124; `ExpDecay` |
| type | [`gauss_tab`](../sig/BALL_ANALYSIS.md#type-gauss_tab) | *a type of its own* |
| type | [`intfunc_tab`](../sig/BALL_ANALYSIS.md#type-intfunc_tab) | *a type of its own* |
| type | [`intnum_tab`](../sig/BALL_ANALYSIS.md#type-intnum_tab) | *a type of its own* |
| type | [`sumnum_tab`](../sig/BALL_ANALYSIS.md#type-sumnum_tab) | *a type of its own* |
| val | [`asympNum`](../sig/BALL_ANALYSIS.md#val-asympnum) | `int -> (int -> IntInf.int -> RealBall.t) * RealBall.t option -> Rational.t list approx` |
| val | [`asympNumRaw`](../sig/BALL_ANALYSIS.md#val-asympnumraw) | `int -> (int -> IntInf.int -> ComplexBall.t) * ComplexBall.t * RealBall.t option -> ComplexBall.t list approx` |
| val | [`bestAppr`](../sig/BALL_ANALYSIS.md#val-bestappr) | `RealBall.t * IntInf.int -> Rational.t` |
| val | [`contFracBall`](../sig/BALL_ANALYSIS.md#val-contfracball) | `RealBall.t * int -> IntInf.int list` |
| val | [`contFracEval`](../sig/BALL_ANALYSIS.md#val-contfraceval) | `int -> cf_tab * ComplexBall.t -> ComplexBall.t` |
| val | [`contFracInit`](../sig/BALL_ANALYSIS.md#val-contfracinit) | `RealBall.t vector * int option -> cf_tab` |
| val | [`derivNum`](../sig/BALL_ANALYSIS.md#val-derivnum) | `int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * int -> ComplexBall.t approx` |
| val | [`fft`](../sig/BALL_ANALYSIS.md#val-fft) | `int -> ComplexBall.t vector * ComplexBall.t vector -> ComplexBall.t vector` |
| val | [`fftInv`](../sig/BALL_ANALYSIS.md#val-fftinv) | `int -> ComplexBall.t vector * ComplexBall.t vector -> ComplexBall.t vector` |
| val | [`intCirc`](../sig/BALL_ANALYSIS.md#val-intcirc) | `int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * RealBall.t * intnum_tab option -> ComplexBall.t approx` |
| val | [`intFuncInit`](../sig/BALL_ANALYSIS.md#val-intfuncinit) | `int -> (int -> ComplexBall.t -> ComplexBall.t) * endpoint * endpoint * intnum_tab option -> intfunc_tab` |
| val | [`intNum`](../sig/BALL_ANALYSIS.md#val-intnum) | `int -> (int -> ComplexBall.t -> ComplexBall.t) * endpoint * endpoint * intnum_tab option -> ComplexBall.t approx` |
| val | [`intNumGauss`](../sig/BALL_ANALYSIS.md#val-intnumgauss) | `int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * ComplexBall.t * gauss_tab option -> ComplexBall.t approx` |
| val | [`intNumGaussInit`](../sig/BALL_ANALYSIS.md#val-intnumgaussinit) | `int -> int option -> gauss_tab` |
| val | [`intNumInit`](../sig/BALL_ANALYSIS.md#val-intnuminit) | `int -> endpoint * endpoint * int option -> intnum_tab` |
| val | [`intNumOsc`](../sig/BALL_ANALYSIS.md#val-intnumosc) | `int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * (int -> RealBall.t -> RealBall.t) -> RealBall.t approx` |
| val | [`intNumRomb`](../sig/BALL_ANALYSIS.md#val-intnumromb) | `int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t -> RealBall.t approx` |
| val | [`laurentSeries`](../sig/BALL_ANALYSIS.md#val-laurentseries) | `int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * int -> {coeffs : ComplexBall.t vector, valuation : int} approx` |
| val | [`limitNum`](../sig/BALL_ANALYSIS.md#val-limitnum) | `int -> (int -> IntInf.int -> ComplexBall.t) * RealBall.t option -> ComplexBall.t approx` |
| val | [`prodEuler`](../sig/BALL_ANALYSIS.md#val-prodeuler) | `int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int * IntInf.int -> ComplexBall.t` |
| val | [`prodEulerRat`](../sig/BALL_ANALYSIS.md#val-prodeulerrat) | `int -> Rational.t vector * Rational.t vector * IntInf.int -> RealBall.t` |
| val | [`prodInf`](../sig/BALL_ANALYSIS.md#val-prodinf) | `int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx` |
| val | [`prodNumRat`](../sig/BALL_ANALYSIS.md#val-prodnumrat) | `int -> Rational.t vector * Rational.t vector * IntInf.int -> ComplexBall.t` |
| val | [`solveReal`](../sig/BALL_ANALYSIS.md#val-solvereal) | `int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t -> RealBall.t approx` |
| val | [`solveStep`](../sig/BALL_ANALYSIS.md#val-solvestep) | `int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t * RealBall.t -> RealBall.t option approx` |
| val | [`sumAlt`](../sig/BALL_ANALYSIS.md#val-sumalt) | `int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx` |
| val | [`sumEulerRat`](../sig/BALL_ANALYSIS.md#val-sumeulerrat) | `int -> Rational.t vector * Rational.t vector * IntInf.int -> RealBall.t` |
| val | [`sumInf`](../sig/BALL_ANALYSIS.md#val-suminf) | `int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx` |
| val | [`sumNum`](../sig/BALL_ANALYSIS.md#val-sumnum) | `int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx` |
| val | [`sumNumAp`](../sig/BALL_ANALYSIS.md#val-sumnumap) | `int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx` |
| val | [`sumNumApInit`](../sig/BALL_ANALYSIS.md#val-sumnumapinit) | `int -> RealBall.t option -> sumnum_tab` |
| val | [`sumNumInit`](../sig/BALL_ANALYSIS.md#val-sumnuminit) | `int -> RealBall.t option -> sumnum_tab` |
| val | [`sumNumLagrange`](../sig/BALL_ANALYSIS.md#val-sumnumlagrange) | `int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx` |
| val | [`sumNumLagrangeInit`](../sig/BALL_ANALYSIS.md#val-sumnumlagrangeinit) | `int -> RealBall.t option -> sumnum_tab` |
| val | [`sumNumMonien`](../sig/BALL_ANALYSIS.md#val-sumnummonien) | `int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx` |
| val | [`sumNumMonienInit`](../sig/BALL_ANALYSIS.md#val-sumnummonieninit) | `int -> RealBall.t option -> sumnum_tab` |
| val | [`sumNumRat`](../sig/BALL_ANALYSIS.md#val-sumnumrat) | `int -> Rational.t vector * Rational.t vector * IntInf.int -> ComplexBall.t` |
| val | [`sumNumSidi`](../sig/BALL_ANALYSIS.md#val-sumnumsidi) | `int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx` |
| val | [`sumPos`](../sig/BALL_ANALYSIS.md#val-sumpos) | `int -> (int -> IntInf.int -> RealBall.t) * IntInf.int -> RealBall.t approx` |

---

<sub>Generated by runedoc from lib/math/realinf/ball\_analysis.sml; do not edit.</sub>
