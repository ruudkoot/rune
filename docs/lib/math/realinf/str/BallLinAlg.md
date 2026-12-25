# structure BallLinAlg

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **BallLinAlg**

|  |  |
| --- | --- |
| Signature | [`BALL_LINALG`](../sig/BALL_LINALG.md) |
| Status | required |
| Members | 65 |
| Tests | not listed |
| Source | [lib/math/realinf/ball\_linalg.sml](../../../../../lib/math/realinf/ball_linalg.sml) |

## Synopsis

```sml
structure BallLinAlg :> BALL_LINALG
```

## Members

What each means is on [`BALL_LINALG`](../sig/BALL_LINALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`complex_mat`](../sig/BALL_LINALG.md#type-complex_mat) | *a type of its own* |
| type | [`real_mat`](../sig/BALL_LINALG.md#type-real_mat) | *a type of its own* |
| val | [`cholesky`](../sig/BALL_LINALG.md#val-cholesky) | `int -> real_mat -> real_mat option` |
| val | [`complexAdd`](../sig/BALL_LINALG.md#val-complexadd) | `int -> complex_mat * complex_mat -> complex_mat` |
| val | [`complexCharPoly`](../sig/BALL_LINALG.md#val-complexcharpoly) | `int -> complex_mat -> BallSeries.complex_series` |
| val | [`complexCholesky`](../sig/BALL_LINALG.md#val-complexcholesky) | `int -> complex_mat -> complex_mat option` |
| val | [`complexCols`](../sig/BALL_LINALG.md#val-complexcols) | `complex_mat -> int` |
| val | [`complexConjTranspose`](../sig/BALL_LINALG.md#val-complexconjtranspose) | `complex_mat -> complex_mat` |
| val | [`complexDet`](../sig/BALL_LINALG.md#val-complexdet) | `int -> complex_mat -> ComplexBall.t` |
| val | [`complexEigenvalues`](../sig/BALL_LINALG.md#val-complexeigenvalues) | `int -> complex_mat -> ComplexBall.t list` |
| val | [`complexExpMat`](../sig/BALL_LINALG.md#val-complexexpmat) | `int -> complex_mat -> complex_mat` |
| val | [`complexFrobeniusNorm`](../sig/BALL_LINALG.md#val-complexfrobeniusnorm) | `int -> complex_mat -> RealBall.t` |
| val | [`complexFromLists`](../sig/BALL_LINALG.md#val-complexfromlists) | `ComplexBall.t list list -> complex_mat` |
| val | [`complexFromRows`](../sig/BALL_LINALG.md#val-complexfromrows) | `ComplexBall.t vector vector -> complex_mat` |
| val | [`complexIdentity`](../sig/BALL_LINALG.md#val-complexidentity) | `int -> complex_mat` |
| val | [`complexInfNorm`](../sig/BALL_LINALG.md#val-complexinfnorm) | `int -> complex_mat -> RealBall.t` |
| val | [`complexInv`](../sig/BALL_LINALG.md#val-complexinv) | `int -> complex_mat -> complex_mat option` |
| val | [`complexLu`](../sig/BALL_LINALG.md#val-complexlu) | `int -> complex_mat -> {l : complex_mat, perm : int list, sign : int, u : complex_mat} option` |
| val | [`complexMat`](../sig/BALL_LINALG.md#val-complexmat) | `ComplexBall.t list list -> complex_mat` |
| val | [`complexMul`](../sig/BALL_LINALG.md#val-complexmul) | `int -> complex_mat * complex_mat -> complex_mat` |
| val | [`complexPow`](../sig/BALL_LINALG.md#val-complexpow) | `int -> complex_mat * int -> complex_mat` |
| val | [`complexQr`](../sig/BALL_LINALG.md#val-complexqr) | `int -> complex_mat -> {q : complex_mat, r : complex_mat}` |
| val | [`complexRows`](../sig/BALL_LINALG.md#val-complexrows) | `complex_mat -> int` |
| val | [`complexScale`](../sig/BALL_LINALG.md#val-complexscale) | `int -> ComplexBall.t * complex_mat -> complex_mat` |
| val | [`complexSolve`](../sig/BALL_LINALG.md#val-complexsolve) | `int -> complex_mat * complex_mat -> complex_mat option` |
| val | [`complexSub`](../sig/BALL_LINALG.md#val-complexsub) | `complex_mat * int * int -> ComplexBall.t` |
| val | [`complexSubMat`](../sig/BALL_LINALG.md#val-complexsubmat) | `int -> complex_mat * complex_mat -> complex_mat` |
| val | [`complexToLists`](../sig/BALL_LINALG.md#val-complextolists) | `complex_mat -> ComplexBall.t list list` |
| val | [`complexTrace`](../sig/BALL_LINALG.md#val-complextrace) | `int -> complex_mat -> ComplexBall.t` |
| val | [`complexTranspose`](../sig/BALL_LINALG.md#val-complextranspose) | `complex_mat -> complex_mat` |
| val | [`complexZero`](../sig/BALL_LINALG.md#val-complexzero) | `int * int -> complex_mat` |
| val | [`jacobi`](../sig/BALL_LINALG.md#val-jacobi) | `int -> real_mat -> {values : RealBall.t vector, vectors : real_mat}` |
| val | [`matEigen`](../sig/BALL_LINALG.md#val-mateigen) | `int -> complex_mat -> {values : ComplexBall.t list, vectors : complex_mat}` |
| val | [`matHouseholder`](../sig/BALL_LINALG.md#val-mathouseholder) | `int -> complex_mat * complex_mat -> complex_mat` |
| val | [`matQr`](../sig/BALL_LINALG.md#val-matqr) | `int -> complex_mat -> {q : complex_mat, r : complex_mat}` |
| val | [`maxMatrixDim`](../sig/BALL_LINALG.md#val-maxmatrixdim) | `int` |
| val | [`normL2`](../sig/BALL_LINALG.md#val-norml2) | `int -> ComplexBall.t vector -> RealBall.t` |
| val | [`normLp`](../sig/BALL_LINALG.md#val-normlp) | `int -> ComplexBall.t vector * RealBall.t option -> RealBall.t` |
| val | [`realAdd`](../sig/BALL_LINALG.md#val-realadd) | `int -> real_mat * real_mat -> real_mat` |
| val | [`realCharPoly`](../sig/BALL_LINALG.md#val-realcharpoly) | `int -> real_mat -> BallSeries.real_series` |
| val | [`realCholesky`](../sig/BALL_LINALG.md#val-realcholesky) | `int -> real_mat -> real_mat option` |
| val | [`realCols`](../sig/BALL_LINALG.md#val-realcols) | `real_mat -> int` |
| val | [`realDet`](../sig/BALL_LINALG.md#val-realdet) | `int -> real_mat -> RealBall.t` |
| val | [`realEigenvaluesSym`](../sig/BALL_LINALG.md#val-realeigenvaluessym) | `int -> real_mat -> RealBall.t list` |
| val | [`realExpMat`](../sig/BALL_LINALG.md#val-realexpmat) | `int -> real_mat -> real_mat` |
| val | [`realFrobeniusNorm`](../sig/BALL_LINALG.md#val-realfrobeniusnorm) | `int -> real_mat -> RealBall.t` |
| val | [`realFromLists`](../sig/BALL_LINALG.md#val-realfromlists) | `RealBall.t list list -> real_mat` |
| val | [`realFromRows`](../sig/BALL_LINALG.md#val-realfromrows) | `RealBall.t vector vector -> real_mat` |
| val | [`realIdentity`](../sig/BALL_LINALG.md#val-realidentity) | `int -> real_mat` |
| val | [`realInfNorm`](../sig/BALL_LINALG.md#val-realinfnorm) | `int -> real_mat -> RealBall.t` |
| val | [`realInv`](../sig/BALL_LINALG.md#val-realinv) | `int -> real_mat -> real_mat option` |
| val | [`realLu`](../sig/BALL_LINALG.md#val-reallu) | `int -> real_mat -> {l : real_mat, perm : int list, sign : int, u : real_mat} option` |
| val | [`realMat`](../sig/BALL_LINALG.md#val-realmat) | `RealBall.t list list -> real_mat` |
| val | [`realMul`](../sig/BALL_LINALG.md#val-realmul) | `int -> real_mat * real_mat -> real_mat` |
| val | [`realPow`](../sig/BALL_LINALG.md#val-realpow) | `int -> real_mat * int -> real_mat` |
| val | [`realQr`](../sig/BALL_LINALG.md#val-realqr) | `int -> real_mat -> {q : real_mat, r : real_mat}` |
| val | [`realRows`](../sig/BALL_LINALG.md#val-realrows) | `real_mat -> int` |
| val | [`realScale`](../sig/BALL_LINALG.md#val-realscale) | `int -> RealBall.t * real_mat -> real_mat` |
| val | [`realSolve`](../sig/BALL_LINALG.md#val-realsolve) | `int -> real_mat * real_mat -> real_mat option` |
| val | [`realSub`](../sig/BALL_LINALG.md#val-realsub) | `real_mat * int * int -> RealBall.t` |
| val | [`realSubMat`](../sig/BALL_LINALG.md#val-realsubmat) | `int -> real_mat * real_mat -> real_mat` |
| val | [`realToLists`](../sig/BALL_LINALG.md#val-realtolists) | `real_mat -> RealBall.t list list` |
| val | [`realTrace`](../sig/BALL_LINALG.md#val-realtrace) | `int -> real_mat -> RealBall.t` |
| val | [`realTranspose`](../sig/BALL_LINALG.md#val-realtranspose) | `real_mat -> real_mat` |
| val | [`realZero`](../sig/BALL_LINALG.md#val-realzero) | `int * int -> real_mat` |

---

<sub>Generated by runedoc from lib/math/realinf/ball\_linalg.sml; do not edit.</sub>
