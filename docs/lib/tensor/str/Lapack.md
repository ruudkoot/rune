# structure Lapack

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Lapack**

|  |  |
| --- | --- |
| Signature | [`LAPACK`](../sig/LAPACK.md) |
| Status | required |
| Members | 64 |
| Tests | not listed |
| Source | [lib/tensor/lapack.sml](../../../../lib/tensor/lapack.sml) |

## Synopsis

```sml
structure Lapack :> LAPACK
```

Pure-SML dense linear algebra across `F64`, `F32`, `C128`, `C64` with
batched 3D+ leading-dimension dispatch and pluggable `LAPACK_BACKEND` hooks.

## Members

What each means is on [`LAPACK`](../sig/LAPACK.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`backend`](../sig/LAPACK.md#type-backend) | `{dgees : (real Tensor.t -> {t : real Tensor.t, values : {im : real, re : real} Tensor.t, z : real Tensor.t}) option, dgeev : (real Tensor.t -> {values : {im : real, re : real} Tensor.t, vectors : {im : real, re : real} Tensor.t}) option, dgeqrf : (qr_mode * real Tensor.t -> {q : real Tensor.t, r : real Tensor.t}) option, dgesvd : (svd_mode * real Tensor.t -> {s : real Tensor.t, u : real Tensor.t, vh : real Tensor.t}) option, dgetrf : (real Tensor.t -> {l : real Tensor.t, p : Int64.int Tensor.t, u : real Tensor.t}) option, dgges : (real Tensor.t * real Tensor.t -> {aa : real Tensor.t, alpha : {im : real, re : real} Tensor.t, bb : real Tensor.t, beta : real Tensor.t, q : real Tensor.t, z : real Tensor.t}) option, dggev : (real Tensor.t * real Tensor.t -> {alpha : {im : real, re : real} Tensor.t, beta : real Tensor.t, leftVectors : {im : real, re : real} Tensor.t option, rightVectors : {im : real, re : real} Tensor.t}) option, dpotrf : (uplo * real Tensor.t -> real Tensor.t) option, dsyevd : (uplo * real Tensor.t -> {values : real Tensor.t, vectors : real Tensor.t}) option, minDim : int, name : string, zgeev : ({im : real, re : real} Tensor.t -> {values : {im : real, re : real} Tensor.t, vectors : {im : real, re : real} Tensor.t}) option, zgesvd : (svd_mode * {im : real, re : real} Tensor.t -> {s : real Tensor.t, u : {im : real, re : real} Tensor.t, vh : {im : real, re : real} Tensor.t}) option, zheevd : (uplo * {im : real, re : real} Tensor.t -> {values : real Tensor.t, vectors : {im : real, re : real} Tensor.t}) option}` |
| datatype | [`gen_eig_type`](../sig/LAPACK.md#type-gen_eig_type) | `AxEqLambdaBx` &#124; `ABxEqLambdaX` &#124; `BAxEqLambdaX` |
| datatype | [`matrix_norm`](../sig/LAPACK.md#type-matrix_norm) | `NormFro` &#124; `NormOne` &#124; `NormInf` &#124; `NormTwo` &#124; `NormNuclear` |
| datatype | [`qr_mode`](../sig/LAPACK.md#type-qr_mode) | `QrReduced` &#124; `QrComplete` &#124; `QrROnly` |
| datatype | [`svd_algo`](../sig/LAPACK.md#type-svd_algo) | `SvdBidiagQr` &#124; `SvdJacobi` |
| datatype | [`svd_mode`](../sig/LAPACK.md#type-svd_mode) | `SvdReduced` &#124; `SvdFull` |
| datatype | [`uplo`](../sig/LAPACK.md#type-uplo) | `Upper` &#124; `Lower` |
| val | [`cholesky`](../sig/LAPACK.md#val-cholesky) | `{uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`choleskyInv`](../sig/LAPACK.md#val-choleskyinv) | `{uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`choleskySolve`](../sig/LAPACK.md#val-choleskysolve) | `{uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`cond`](../sig/LAPACK.md#val-cond) | `{norm : matrix_norm} -> 'a Tensor.t -> real Tensor.t` |
| val | [`currentBackend`](../sig/LAPACK.md#val-currentbackend) | `unit -> backend` |
| val | [`det`](../sig/LAPACK.md#val-det) | `'a Tensor.t -> 'a Tensor.t` |
| val | [`eig`](../sig/LAPACK.md#val-eig) | `real Tensor.t -> {values : {im : real, re : real} Tensor.t, vectors : {im : real, re : real} Tensor.t}` |
| val | [`eigC64`](../sig/LAPACK.md#val-eigc64) | `{im : Real32.real, re : Real32.real} Tensor.t -> {values : {im : Real32.real, re : Real32.real} Tensor.t, vectors : {im : Real32.real, re : Real32.real} Tensor.t}` |
| val | [`eigComplex`](../sig/LAPACK.md#val-eigcomplex) | `{im : real, re : real} Tensor.t -> {values : {im : real, re : real} Tensor.t, vectors : {im : real, re : real} Tensor.t}` |
| val | [`eigF32`](../sig/LAPACK.md#val-eigf32) | `Real32.real Tensor.t -> {values : {im : Real32.real, re : Real32.real} Tensor.t, vectors : {im : Real32.real, re : Real32.real} Tensor.t}` |
| val | [`eigGen`](../sig/LAPACK.md#val-eiggen) | `real Tensor.t * real Tensor.t -> {alpha : {im : real, re : real} Tensor.t, beta : real Tensor.t, leftVectors : {im : real, re : real} Tensor.t option, rightVectors : {im : real, re : real} Tensor.t}` |
| val | [`eigGenComplex`](../sig/LAPACK.md#val-eiggencomplex) | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {alpha : {im : real, re : real} Tensor.t, beta : {im : real, re : real} Tensor.t, leftVectors : {im : real, re : real} Tensor.t option, rightVectors : {im : real, re : real} Tensor.t}` |
| val | [`eigh`](../sig/LAPACK.md#val-eigh) | `{uplo : uplo} -> 'a Tensor.t -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | [`eighGen`](../sig/LAPACK.md#val-eighgen) | `{itype : gen_eig_type, uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | [`eigvals`](../sig/LAPACK.md#val-eigvals) | `real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`eigvalsComplex`](../sig/LAPACK.md#val-eigvalscomplex) | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`eigvalsh`](../sig/LAPACK.md#val-eigvalsh) | `{uplo : uplo} -> 'a Tensor.t -> real Tensor.t` |
| val | [`expm`](../sig/LAPACK.md#val-expm) | `'a Tensor.t -> 'a Tensor.t` |
| val | [`inv`](../sig/LAPACK.md#val-inv) | `'a Tensor.t -> 'a Tensor.t` |
| val | [`ldlt`](../sig/LAPACK.md#val-ldlt) | `{uplo : uplo} -> 'a Tensor.t -> {d : 'a Tensor.t, l : 'a Tensor.t, perm : Int64.int Tensor.t}` |
| val | [`logm`](../sig/LAPACK.md#val-logm) | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`logmReal`](../sig/LAPACK.md#val-logmreal) | `real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`lq`](../sig/LAPACK.md#val-lq) | `{mode : qr_mode} -> 'a Tensor.t -> {l : 'a Tensor.t, q : 'a Tensor.t}` |
| val | [`lstsq`](../sig/LAPACK.md#val-lstsq) | `{rcond : real option} -> 'a Tensor.t * 'a Tensor.t -> {rank : Int64.int Tensor.t, residuals : real Tensor.t, singularValues : real Tensor.t, solution : 'a Tensor.t}` |
| val | [`lu`](../sig/LAPACK.md#val-lu) | `'a Tensor.t -> {l : 'a Tensor.t, p : Int64.int Tensor.t, u : 'a Tensor.t}` |
| val | [`lyapunovContinuous`](../sig/LAPACK.md#val-lyapunovcontinuous) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`lyapunovDiscrete`](../sig/LAPACK.md#val-lyapunovdiscrete) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`matrixNorm`](../sig/LAPACK.md#val-matrixnorm) | `matrix_norm -> 'a Tensor.t -> real Tensor.t` |
| val | [`matrixPower`](../sig/LAPACK.md#val-matrixpower) | `'a Tensor.t * int -> 'a Tensor.t` |
| val | [`matrixRank`](../sig/LAPACK.md#val-matrixrank) | `{tol : real option} -> 'a Tensor.t -> Int64.int Tensor.t` |
| val | [`pinv`](../sig/LAPACK.md#val-pinv) | `{rcond : real option} -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`polar`](../sig/LAPACK.md#val-polar) | `{side : Blas.side} -> 'a Tensor.t -> {p : 'a Tensor.t, u : 'a Tensor.t}` |
| val | [`pureBackend`](../sig/LAPACK.md#val-purebackend) | `backend` |
| val | [`qr`](../sig/LAPACK.md#val-qr) | `{mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}` |
| val | [`qrPivoted`](../sig/LAPACK.md#val-qrpivoted) | `{mode : qr_mode} -> 'a Tensor.t -> {perm : Int64.int Tensor.t, q : 'a Tensor.t, r : 'a Tensor.t}` |
| val | [`qzComplex`](../sig/LAPACK.md#val-qzcomplex) | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {aa : {im : real, re : real} Tensor.t, alpha : {im : real, re : real} Tensor.t, bb : {im : real, re : real} Tensor.t, beta : {im : real, re : real} Tensor.t, q : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t}` |
| val | [`qzReal`](../sig/LAPACK.md#val-qzreal) | `real Tensor.t * real Tensor.t -> {aa : real Tensor.t, alpha : {im : real, re : real} Tensor.t, bb : real Tensor.t, beta : real Tensor.t, q : real Tensor.t, z : real Tensor.t}` |
| val | [`registerBackend`](../sig/LAPACK.md#val-registerbackend) | `backend -> unit` |
| val | [`rq`](../sig/LAPACK.md#val-rq) | `{mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}` |
| val | [`schurC64`](../sig/LAPACK.md#val-schurc64) | `{im : Real32.real, re : Real32.real} Tensor.t -> {t : {im : Real32.real, re : Real32.real} Tensor.t, values : {im : Real32.real, re : Real32.real} Tensor.t, z : {im : Real32.real, re : Real32.real} Tensor.t}` |
| val | [`schurComplex`](../sig/LAPACK.md#val-schurcomplex) | `{im : real, re : real} Tensor.t -> {t : {im : real, re : real} Tensor.t, values : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t}` |
| val | [`schurF32`](../sig/LAPACK.md#val-schurf32) | `Real32.real Tensor.t -> {t : Real32.real Tensor.t, values : {im : Real32.real, re : Real32.real} Tensor.t, z : Real32.real Tensor.t}` |
| val | [`schurReal`](../sig/LAPACK.md#val-schurreal) | `real Tensor.t -> {t : real Tensor.t, values : {im : real, re : real} Tensor.t, z : real Tensor.t}` |
| val | [`slogdet`](../sig/LAPACK.md#val-slogdet) | `'a Tensor.t -> {logabsdet : real Tensor.t, sign : 'a Tensor.t}` |
| val | [`solve`](../sig/LAPACK.md#val-solve) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`solveBanded`](../sig/LAPACK.md#val-solvebanded) | `{ab : 'a Tensor.t, kl : int, ku : int, rhs : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`solveSpdTridiagonal`](../sig/LAPACK.md#val-solvespdtridiagonal) | `{diag : 'a Tensor.t, offDiag : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`solveTriangular`](../sig/LAPACK.md#val-solvetriangular) | `{trans : Blas.trans, unitDiag : bool, uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`solveTridiagonal`](../sig/LAPACK.md#val-solvetridiagonal) | `{diag : 'a Tensor.t, lower : 'a Tensor.t, rhs : 'a Tensor.t, upper : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`sqrtm`](../sig/LAPACK.md#val-sqrtm) | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`sqrtmReal`](../sig/LAPACK.md#val-sqrtmreal) | `real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`svd`](../sig/LAPACK.md#val-svd) | `{algo : svd_algo, mode : svd_mode} -> 'a Tensor.t -> {s : real Tensor.t, u : 'a Tensor.t, vh : 'a Tensor.t}` |
| val | [`svd2x2`](../sig/LAPACK.md#val-svd2x2) | `real * real * real * real -> {s1 : real, s2 : real, u : real * real * real * real, vt : real * real * real * real}` |
| val | [`svd3x3`](../sig/LAPACK.md#val-svd3x3) | `real Tensor.t -> {s : real * real * real, u : real Tensor.t, vt : real Tensor.t}` |
| val | [`svdvals`](../sig/LAPACK.md#val-svdvals) | `'a Tensor.t -> real Tensor.t` |
| val | [`sylvester`](../sig/LAPACK.md#val-sylvester) | `'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`withBackend`](../sig/LAPACK.md#val-withbackend) | `backend -> (unit -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/tensor/lapack.sml; do not edit.</sub>
