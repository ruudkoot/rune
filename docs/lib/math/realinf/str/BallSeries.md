# structure BallSeries

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **BallSeries**

|  |  |
| --- | --- |
| Signature | [`BALL_SERIES`](../sig/BALL_SERIES.md) |
| Status | required |
| Members | 54 |
| Tests | not listed |
| Source | [lib/math/realinf/ball\_series.sml](../../../../../lib/math/realinf/ball_series.sml) |

## Synopsis

```sml
structure BallSeries :> BALL_SERIES
```

## Members

What each means is on [`BALL_SERIES`](../sig/BALL_SERIES.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`complex_series`](../sig/BALL_SERIES.md#type-complex_series) | *a type of its own* |
| type | [`real_series`](../sig/BALL_SERIES.md#type-real_series) | *a type of its own* |
| val | [`complexAdd`](../sig/BALL_SERIES.md#val-complexadd) | `int -> complex_series * complex_series -> complex_series` |
| val | [`complexAtan`](../sig/BALL_SERIES.md#val-complexatan) | `int -> int * complex_series -> complex_series` |
| val | [`complexCoeff`](../sig/BALL_SERIES.md#val-complexcoeff) | `complex_series * int -> ComplexBall.t` |
| val | [`complexCompose`](../sig/BALL_SERIES.md#val-complexcompose) | `int -> int * complex_series * complex_series -> complex_series` |
| val | [`complexConst`](../sig/BALL_SERIES.md#val-complexconst) | `ComplexBall.t -> complex_series` |
| val | [`complexDeriv`](../sig/BALL_SERIES.md#val-complexderiv) | `int -> complex_series -> complex_series` |
| val | [`complexDivide`](../sig/BALL_SERIES.md#val-complexdivide) | `int -> int * complex_series * complex_series -> complex_series` |
| val | [`complexEval`](../sig/BALL_SERIES.md#val-complexeval) | `int -> complex_series * ComplexBall.t -> ComplexBall.t` |
| val | [`complexEvalDeriv`](../sig/BALL_SERIES.md#val-complexevalderiv) | `int -> complex_series * ComplexBall.t -> ComplexBall.t * ComplexBall.t` |
| val | [`complexExp`](../sig/BALL_SERIES.md#val-complexexp) | `int -> int * complex_series -> complex_series` |
| val | [`complexFromList`](../sig/BALL_SERIES.md#val-complexfromlist) | `ComplexBall.t list -> complex_series` |
| val | [`complexIntegral`](../sig/BALL_SERIES.md#val-complexintegral) | `int -> complex_series -> complex_series` |
| val | [`complexInv`](../sig/BALL_SERIES.md#val-complexinv) | `int -> int * complex_series -> complex_series` |
| val | [`complexLength`](../sig/BALL_SERIES.md#val-complexlength) | `complex_series -> int` |
| val | [`complexLn`](../sig/BALL_SERIES.md#val-complexln) | `int -> int * complex_series -> complex_series` |
| val | [`complexMul`](../sig/BALL_SERIES.md#val-complexmul) | `int -> int * complex_series * complex_series -> complex_series` |
| val | [`complexNeg`](../sig/BALL_SERIES.md#val-complexneg) | `complex_series -> complex_series` |
| val | [`complexRevert`](../sig/BALL_SERIES.md#val-complexrevert) | `int -> int * complex_series -> complex_series` |
| val | [`complexScale`](../sig/BALL_SERIES.md#val-complexscale) | `int -> ComplexBall.t * complex_series -> complex_series` |
| val | [`complexSinCos`](../sig/BALL_SERIES.md#val-complexsincos) | `int -> int * complex_series -> complex_series * complex_series` |
| val | [`complexSqrt`](../sig/BALL_SERIES.md#val-complexsqrt) | `int -> int * complex_series -> complex_series` |
| val | [`complexSub`](../sig/BALL_SERIES.md#val-complexsub) | `int -> complex_series * complex_series -> complex_series` |
| val | [`complexToList`](../sig/BALL_SERIES.md#val-complextolist) | `complex_series -> ComplexBall.t list` |
| val | [`complexTruncate`](../sig/BALL_SERIES.md#val-complextruncate) | `int * complex_series -> complex_series` |
| val | [`complexVar`](../sig/BALL_SERIES.md#val-complexvar) | `ComplexBall.t -> complex_series` |
| val | [`complexZero`](../sig/BALL_SERIES.md#val-complexzero) | `complex_series` |
| val | [`realAdd`](../sig/BALL_SERIES.md#val-realadd) | `int -> real_series * real_series -> real_series` |
| val | [`realAtan`](../sig/BALL_SERIES.md#val-realatan) | `int -> int * real_series -> real_series` |
| val | [`realCoeff`](../sig/BALL_SERIES.md#val-realcoeff) | `real_series * int -> RealBall.t` |
| val | [`realCompose`](../sig/BALL_SERIES.md#val-realcompose) | `int -> int * real_series * real_series -> real_series` |
| val | [`realConst`](../sig/BALL_SERIES.md#val-realconst) | `RealBall.t -> real_series` |
| val | [`realDeriv`](../sig/BALL_SERIES.md#val-realderiv) | `int -> real_series -> real_series` |
| val | [`realDivide`](../sig/BALL_SERIES.md#val-realdivide) | `int -> int * real_series * real_series -> real_series` |
| val | [`realEval`](../sig/BALL_SERIES.md#val-realeval) | `int -> real_series * RealBall.t -> RealBall.t` |
| val | [`realEvalDeriv`](../sig/BALL_SERIES.md#val-realevalderiv) | `int -> real_series * RealBall.t -> RealBall.t * RealBall.t` |
| val | [`realExp`](../sig/BALL_SERIES.md#val-realexp) | `int -> int * real_series -> real_series` |
| val | [`realFromList`](../sig/BALL_SERIES.md#val-realfromlist) | `RealBall.t list -> real_series` |
| val | [`realIntegral`](../sig/BALL_SERIES.md#val-realintegral) | `int -> real_series -> real_series` |
| val | [`realInv`](../sig/BALL_SERIES.md#val-realinv) | `int -> int * real_series -> real_series` |
| val | [`realLength`](../sig/BALL_SERIES.md#val-reallength) | `real_series -> int` |
| val | [`realLn`](../sig/BALL_SERIES.md#val-realln) | `int -> int * real_series -> real_series` |
| val | [`realMul`](../sig/BALL_SERIES.md#val-realmul) | `int -> int * real_series * real_series -> real_series` |
| val | [`realNeg`](../sig/BALL_SERIES.md#val-realneg) | `real_series -> real_series` |
| val | [`realRevert`](../sig/BALL_SERIES.md#val-realrevert) | `int -> int * real_series -> real_series` |
| val | [`realScale`](../sig/BALL_SERIES.md#val-realscale) | `int -> RealBall.t * real_series -> real_series` |
| val | [`realSinCos`](../sig/BALL_SERIES.md#val-realsincos) | `int -> int * real_series -> real_series * real_series` |
| val | [`realSqrt`](../sig/BALL_SERIES.md#val-realsqrt) | `int -> int * real_series -> real_series` |
| val | [`realSub`](../sig/BALL_SERIES.md#val-realsub) | `int -> real_series * real_series -> real_series` |
| val | [`realToList`](../sig/BALL_SERIES.md#val-realtolist) | `real_series -> RealBall.t list` |
| val | [`realTruncate`](../sig/BALL_SERIES.md#val-realtruncate) | `int * real_series -> real_series` |
| val | [`realVar`](../sig/BALL_SERIES.md#val-realvar) | `RealBall.t -> real_series` |
| val | [`realZero`](../sig/BALL_SERIES.md#val-realzero) | `real_series` |

---

<sub>Generated by runedoc from lib/math/realinf/ball\_series.sml; do not edit.</sub>
