# structure Lapack

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Lapack**

|  |  |
| --- | --- |
| Signature | [`LAPACK`](../sig/LAPACK.md) |
| Status | required |
| Members | 143 |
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
| datatype | [`eig_range`](../sig/LAPACK.md#type-eig_range) | `EigAll` &#124; `EigValue` &#124; `EigIndex` |
| type | [`expert_solve_result`](../sig/LAPACK.md#type-expert_solve_result) | `{berr : real Tensor.t, equilibrated : bool, ferr : real Tensor.t, rcond : real, solution : 'a Tensor.t}` |
| datatype | [`gen_eig_type`](../sig/LAPACK.md#type-gen_eig_type) | `AxEqLambdaBx` &#124; `ABxEqLambdaX` &#124; `BAxEqLambdaX` |
| datatype | [`matrix_norm`](../sig/LAPACK.md#type-matrix_norm) | `NormFro` &#124; `NormOne` &#124; `NormInf` &#124; `NormTwo` &#124; `NormNuclear` |
| datatype | [`orth_method`](../sig/LAPACK.md#type-orth_method) | `OrthMgsReorth` &#124; `OrthHouseholder` |
| datatype | [`pack_kind`](../sig/LAPACK.md#type-pack_kind) | `PackTriangular` &#124; `PackSymmetric` &#124; `PackHermitian` |
| type | [`packed_ldlt`](../sig/LAPACK.md#type-packed_ldlt) | `{data : 'a Tensor.t, ipiv : Int64.int Tensor.t, n : int, uplo : uplo}` |
| datatype | [`qr_mode`](../sig/LAPACK.md#type-qr_mode) | `QrReduced` &#124; `QrComplete` &#124; `QrROnly` |
| type | [`rfp`](../sig/LAPACK.md#type-rfp) | `{data : 'a Tensor.t, n : int, transr : Blas.trans, uplo : uplo}` |
| datatype | [`svd_algo`](../sig/LAPACK.md#type-svd_algo) | `SvdBidiagQr` &#124; `SvdJacobi` |
| datatype | [`svd_mode`](../sig/LAPACK.md#type-svd_mode) | `SvdReduced` &#124; `SvdFull` |
| datatype | [`uplo`](../sig/LAPACK.md#type-uplo) | `Upper` &#124; `Lower` |
| val | [`bandedSlogdet`](../sig/LAPACK.md#val-bandedslogdet) | `{data : 'a Tensor.t, kl : int, ku : int, m : int, n : int} -> {logabsdet : real, sign : 'a}` |
| val | [`bandedSpdSlogdet`](../sig/LAPACK.md#val-bandedspdslogdet) | `{data : 'a Tensor.t, k : int, n : int, uplo : Blas.uplo} -> real` |
| val | [`bandedToFull`](../sig/LAPACK.md#val-bandedtofull) | `{data : 'a Tensor.t, kl : int, ku : int, m : int, n : int} -> 'a Tensor.t` |
| val | [`care`](../sig/LAPACK.md#val-care) | `{a : real Tensor.t, b : real Tensor.t, q : real Tensor.t, r : real Tensor.t, s : real Tensor.t option} -> real Tensor.t` |
| val | [`cholDowndate`](../sig/LAPACK.md#val-choldowndate) | `{uplo : uplo} -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`cholUpdate`](../sig/LAPACK.md#val-cholupdate) | `{uplo : uplo} -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`cholesky`](../sig/LAPACK.md#val-cholesky) | `{uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`choleskyInv`](../sig/LAPACK.md#val-choleskyinv) | `{uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`choleskySolve`](../sig/LAPACK.md#val-choleskysolve) | `{uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`cond`](../sig/LAPACK.md#val-cond) | `{norm : matrix_norm} -> 'a Tensor.t -> real Tensor.t` |
| val | [`coshm`](../sig/LAPACK.md#val-coshm) | `'a Tensor.t -> 'a Tensor.t` |
| val | [`cosm`](../sig/LAPACK.md#val-cosm) | `'a Tensor.t -> 'a Tensor.t` |
| val | [`currentBackend`](../sig/LAPACK.md#val-currentbackend) | `unit -> backend` |
| val | [`dare`](../sig/LAPACK.md#val-dare) | `{a : real Tensor.t, b : real Tensor.t, q : real Tensor.t, r : real Tensor.t, s : real Tensor.t option} -> real Tensor.t` |
| val | [`det`](../sig/LAPACK.md#val-det) | `'a Tensor.t -> 'a Tensor.t` |
| val | [`eig`](../sig/LAPACK.md#val-eig) | `real Tensor.t -> {values : {im : real, re : real} Tensor.t, vectors : {im : real, re : real} Tensor.t}` |
| val | [`eigBoth`](../sig/LAPACK.md#val-eigboth) | `real Tensor.t -> {leftVectors : {im : real, re : real} Tensor.t, rightVectors : {im : real, re : real} Tensor.t, values : {im : real, re : real} Tensor.t}` |
| val | [`eigBothComplex`](../sig/LAPACK.md#val-eigbothcomplex) | `{im : real, re : real} Tensor.t -> {leftVectors : {im : real, re : real} Tensor.t, rightVectors : {im : real, re : real} Tensor.t, values : {im : real, re : real} Tensor.t}` |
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
| val | [`expmCond`](../sig/LAPACK.md#val-expmcond) | `real Tensor.t -> real` |
| val | [`expmFrechet`](../sig/LAPACK.md#val-expmfrechet) | `real Tensor.t * real Tensor.t -> {frechet : real Tensor.t, value : real Tensor.t}` |
| val | [`expmFrechetComplex`](../sig/LAPACK.md#val-expmfrechetcomplex) | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | [`fullToBanded`](../sig/LAPACK.md#val-fulltobanded) | `{kl : int, ku : int} -> 'a Tensor.t -> {data : 'a Tensor.t, kl : int, ku : int, m : int, n : int}` |
| val | [`fullToPacked`](../sig/LAPACK.md#val-fulltopacked) | `{uplo : uplo} -> 'a Tensor.t -> {data : 'a Tensor.t, n : int, uplo : Blas.uplo}` |
| val | [`fullToRfp`](../sig/LAPACK.md#val-fulltorfp) | `{transr : Blas.trans, uplo : uplo} -> 'a Tensor.t -> 'a rfp` |
| val | [`fullToSymBanded`](../sig/LAPACK.md#val-fulltosymbanded) | `{k : int, uplo : uplo} -> 'a Tensor.t -> {data : 'a Tensor.t, k : int, n : int, uplo : Blas.uplo}` |
| val | [`funm`](../sig/LAPACK.md#val-funm) | `{deriv : (int * {im : real, re : real} -> {im : real, re : real}) option, f : {im : real, re : real} -> {im : real, re : real}} -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`funmReal`](../sig/LAPACK.md#val-funmreal) | `{deriv : (int * {im : real, re : real} -> {im : real, re : real}) option, f : {im : real, re : real} -> {im : real, re : real}} -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`gecon`](../sig/LAPACK.md#val-gecon) | `{norm : matrix_norm} -> 'a Tensor.t -> real` |
| val | [`geequ`](../sig/LAPACK.md#val-geequ) | `'a Tensor.t -> {amax : real, c : real Tensor.t, colcnd : real, r : real Tensor.t, rowcnd : real}` |
| val | [`gesvx`](../sig/LAPACK.md#val-gesvx) | `{equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result` |
| val | [`ggglm`](../sig/LAPACK.md#val-ggglm) | `{a : 'a Tensor.t, b : 'a Tensor.t, d : 'a Tensor.t} -> {x : 'a Tensor.t, y : 'a Tensor.t}` |
| val | [`gglse`](../sig/LAPACK.md#val-gglse) | `{a : 'a Tensor.t, b : 'a Tensor.t, c : 'a Tensor.t, d : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`ggsvd3`](../sig/LAPACK.md#val-ggsvd3) | `real Tensor.t * real Tensor.t -> {c : real Tensor.t, k : int, l : int, q : real Tensor.t, r : real Tensor.t, s : real Tensor.t, u : real Tensor.t, v : real Tensor.t}` |
| val | [`gqr`](../sig/LAPACK.md#val-gqr) | `'a Tensor.t * 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, t : 'a Tensor.t, z : 'a Tensor.t}` |
| val | [`grq`](../sig/LAPACK.md#val-grq) | `'a Tensor.t * 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, t : 'a Tensor.t, z : 'a Tensor.t}` |
| val | [`hptrf`](../sig/LAPACK.md#val-hptrf) | `{data : 'a Tensor.t, n : int, uplo : Blas.uplo} -> 'a packed_ldlt` |
| val | [`hptrs`](../sig/LAPACK.md#val-hptrs) | `'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t` |
| val | [`inv`](../sig/LAPACK.md#val-inv) | `'a Tensor.t -> 'a Tensor.t` |
| val | [`invToeplitz`](../sig/LAPACK.md#val-invtoeplitz) | `{firstCol : 'a Tensor.t, firstRow : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`ldlt`](../sig/LAPACK.md#val-ldlt) | `{uplo : uplo} -> 'a Tensor.t -> {d : 'a Tensor.t, l : 'a Tensor.t, perm : Int64.int Tensor.t}` |
| val | [`logm`](../sig/LAPACK.md#val-logm) | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`logmCond`](../sig/LAPACK.md#val-logmcond) | `{im : real, re : real} Tensor.t -> real` |
| val | [`logmFrechet`](../sig/LAPACK.md#val-logmfrechet) | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | [`logmFrechetReal`](../sig/LAPACK.md#val-logmfrechetreal) | `real Tensor.t * real Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | [`logmReal`](../sig/LAPACK.md#val-logmreal) | `real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`lq`](../sig/LAPACK.md#val-lq) | `{mode : qr_mode} -> 'a Tensor.t -> {l : 'a Tensor.t, q : 'a Tensor.t}` |
| val | [`lstsq`](../sig/LAPACK.md#val-lstsq) | `{rcond : real option} -> 'a Tensor.t * 'a Tensor.t -> {rank : Int64.int Tensor.t, residuals : real Tensor.t, singularValues : real Tensor.t, solution : 'a Tensor.t}` |
| val | [`lu`](../sig/LAPACK.md#val-lu) | `'a Tensor.t -> {l : 'a Tensor.t, p : Int64.int Tensor.t, u : 'a Tensor.t}` |
| val | [`lyapunovContinuous`](../sig/LAPACK.md#val-lyapunovcontinuous) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`lyapunovDiscrete`](../sig/LAPACK.md#val-lyapunovdiscrete) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`matrixNorm`](../sig/LAPACK.md#val-matrixnorm) | `matrix_norm -> 'a Tensor.t -> real Tensor.t` |
| val | [`matrixPower`](../sig/LAPACK.md#val-matrixpower) | `'a Tensor.t * int -> 'a Tensor.t` |
| val | [`matrixRank`](../sig/LAPACK.md#val-matrixrank) | `{tol : real option} -> 'a Tensor.t -> Int64.int Tensor.t` |
| val | [`matrixRealPower`](../sig/LAPACK.md#val-matrixrealpower) | `{im : real, re : real} Tensor.t * real -> {im : real, re : real} Tensor.t` |
| val | [`matrixRealPowerReal`](../sig/LAPACK.md#val-matrixrealpowerreal) | `real Tensor.t * real -> {im : real, re : real} Tensor.t` |
| val | [`orth`](../sig/LAPACK.md#val-orth) | `{method : orth_method, tol : real option} -> 'a Tensor.t -> {q : 'a Tensor.t, rank : int}` |
| val | [`packedToFull`](../sig/LAPACK.md#val-packedtofull) | `{kind : pack_kind} -> {data : 'a Tensor.t, n : int, uplo : Blas.uplo} -> 'a Tensor.t` |
| val | [`pbtrf`](../sig/LAPACK.md#val-pbtrf) | `{data : 'a Tensor.t, k : int, n : int, uplo : Blas.uplo} -> {data : 'a Tensor.t, k : int, n : int, uplo : Blas.uplo}` |
| val | [`pbtrs`](../sig/LAPACK.md#val-pbtrs) | `{data : 'a Tensor.t, k : int, n : int, uplo : Blas.uplo} * 'a Tensor.t -> 'a Tensor.t` |
| val | [`pep`](../sig/LAPACK.md#val-pep) | `real Tensor.t list -> {alpha : {im : real, re : real} Tensor.t, backwardErrors : real Tensor.t, beta : real Tensor.t, rightVectors : {im : real, re : real} Tensor.t}` |
| val | [`pinv`](../sig/LAPACK.md#val-pinv) | `{rcond : real option} -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`pocon`](../sig/LAPACK.md#val-pocon) | `{uplo : uplo} -> 'a Tensor.t -> real` |
| val | [`poequ`](../sig/LAPACK.md#val-poequ) | `'a Tensor.t -> {amax : real, s : real Tensor.t, scond : real}` |
| val | [`polar`](../sig/LAPACK.md#val-polar) | `{side : Blas.side} -> 'a Tensor.t -> {p : 'a Tensor.t, u : 'a Tensor.t}` |
| val | [`posvx`](../sig/LAPACK.md#val-posvx) | `{equilibrate : bool, uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result` |
| val | [`pptrf`](../sig/LAPACK.md#val-pptrf) | `{data : 'a Tensor.t, n : int, uplo : Blas.uplo} -> {data : 'a Tensor.t, n : int, uplo : Blas.uplo}` |
| val | [`pptrs`](../sig/LAPACK.md#val-pptrs) | `{data : 'a Tensor.t, n : int, uplo : Blas.uplo} * 'a Tensor.t -> 'a Tensor.t` |
| val | [`pureBackend`](../sig/LAPACK.md#val-purebackend) | `backend` |
| val | [`qep`](../sig/LAPACK.md#val-qep) | `{c : real Tensor.t, k : real Tensor.t, m : real Tensor.t} -> {alpha : {im : real, re : real} Tensor.t, backwardErrors : real Tensor.t, beta : real Tensor.t, leftVectors : {im : real, re : real} Tensor.t, rightVectors : {im : real, re : real} Tensor.t}` |
| val | [`qr`](../sig/LAPACK.md#val-qr) | `{mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}` |
| val | [`qrDeleteCol`](../sig/LAPACK.md#val-qrdeletecol) | `{col : int, q : real Tensor.t, r : real Tensor.t} -> {q : real Tensor.t, r : real Tensor.t}` |
| val | [`qrInsertCol`](../sig/LAPACK.md#val-qrinsertcol) | `{col : int, q : real Tensor.t, r : real Tensor.t, v : real Tensor.t} -> {q : real Tensor.t, r : real Tensor.t}` |
| val | [`qrPivoted`](../sig/LAPACK.md#val-qrpivoted) | `{mode : qr_mode} -> 'a Tensor.t -> {perm : Int64.int Tensor.t, q : 'a Tensor.t, r : 'a Tensor.t}` |
| val | [`qrUpdate`](../sig/LAPACK.md#val-qrupdate) | `{q : real Tensor.t, r : real Tensor.t, u : real Tensor.t, v : real Tensor.t} -> {q : real Tensor.t, r : real Tensor.t}` |
| val | [`qzComplex`](../sig/LAPACK.md#val-qzcomplex) | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {aa : {im : real, re : real} Tensor.t, alpha : {im : real, re : real} Tensor.t, bb : {im : real, re : real} Tensor.t, beta : {im : real, re : real} Tensor.t, q : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t}` |
| val | [`qzReal`](../sig/LAPACK.md#val-qzreal) | `real Tensor.t * real Tensor.t -> {aa : real Tensor.t, alpha : {im : real, re : real} Tensor.t, bb : real Tensor.t, beta : real Tensor.t, q : real Tensor.t, z : real Tensor.t}` |
| val | [`registerBackend`](../sig/LAPACK.md#val-registerbackend) | `backend -> unit` |
| val | [`rfpToFull`](../sig/LAPACK.md#val-rfptofull) | `{kind : pack_kind} -> 'a rfp -> 'a Tensor.t` |
| val | [`rq`](../sig/LAPACK.md#val-rq) | `{mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}` |
| val | [`sbev`](../sig/LAPACK.md#val-sbev) | `{data : 'a Tensor.t, k : int, n : int, uplo : Blas.uplo} -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | [`schurC64`](../sig/LAPACK.md#val-schurc64) | `{im : Real32.real, re : Real32.real} Tensor.t -> {t : {im : Real32.real, re : Real32.real} Tensor.t, values : {im : Real32.real, re : Real32.real} Tensor.t, z : {im : Real32.real, re : Real32.real} Tensor.t}` |
| val | [`schurComplex`](../sig/LAPACK.md#val-schurcomplex) | `{im : real, re : real} Tensor.t -> {t : {im : real, re : real} Tensor.t, values : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t}` |
| val | [`schurF32`](../sig/LAPACK.md#val-schurf32) | `Real32.real Tensor.t -> {t : Real32.real Tensor.t, values : {im : Real32.real, re : Real32.real} Tensor.t, z : Real32.real Tensor.t}` |
| val | [`schurReal`](../sig/LAPACK.md#val-schurreal) | `real Tensor.t -> {t : real Tensor.t, values : {im : real, re : real} Tensor.t, z : real Tensor.t}` |
| val | [`sinCosm`](../sig/LAPACK.md#val-sincosm) | `'a Tensor.t -> {cos : 'a Tensor.t, sin : 'a Tensor.t}` |
| val | [`sinhCoshm`](../sig/LAPACK.md#val-sinhcoshm) | `'a Tensor.t -> {cosh : 'a Tensor.t, sinh : 'a Tensor.t}` |
| val | [`sinhm`](../sig/LAPACK.md#val-sinhm) | `'a Tensor.t -> 'a Tensor.t` |
| val | [`sinm`](../sig/LAPACK.md#val-sinm) | `'a Tensor.t -> 'a Tensor.t` |
| val | [`slogdet`](../sig/LAPACK.md#val-slogdet) | `'a Tensor.t -> {logabsdet : real Tensor.t, sign : 'a Tensor.t}` |
| val | [`solve`](../sig/LAPACK.md#val-solve) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`solveBanded`](../sig/LAPACK.md#val-solvebanded) | `{ab : 'a Tensor.t, kl : int, ku : int, rhs : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`solveSpdTridiagonal`](../sig/LAPACK.md#val-solvespdtridiagonal) | `{diag : 'a Tensor.t, offDiag : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`solveToeplitz`](../sig/LAPACK.md#val-solvetoeplitz) | `{firstCol : 'a Tensor.t, firstRow : 'a Tensor.t option, rhs : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`solveTriangular`](../sig/LAPACK.md#val-solvetriangular) | `{trans : Blas.trans, unitDiag : bool, uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`solveTridiagonal`](../sig/LAPACK.md#val-solvetridiagonal) | `{diag : 'a Tensor.t, lower : 'a Tensor.t, rhs : 'a Tensor.t, upper : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`sptrf`](../sig/LAPACK.md#val-sptrf) | `{data : 'a Tensor.t, n : int, uplo : Blas.uplo} -> 'a packed_ldlt` |
| val | [`sptrs`](../sig/LAPACK.md#val-sptrs) | `'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t` |
| val | [`sqrtm`](../sig/LAPACK.md#val-sqrtm) | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`sqrtmCond`](../sig/LAPACK.md#val-sqrtmcond) | `{im : real, re : real} Tensor.t -> real` |
| val | [`sqrtmFrechet`](../sig/LAPACK.md#val-sqrtmfrechet) | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | [`sqrtmFrechetReal`](../sig/LAPACK.md#val-sqrtmfrechetreal) | `real Tensor.t * real Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | [`sqrtmReal`](../sig/LAPACK.md#val-sqrtmreal) | `real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`stevr`](../sig/LAPACK.md#val-stevr) | `{abstol : real option, range : eig_range} -> {diag : real Tensor.t, offDiag : real Tensor.t} -> {values : real Tensor.t, vectors : real Tensor.t}` |
| val | [`svd`](../sig/LAPACK.md#val-svd) | `{algo : svd_algo, mode : svd_mode} -> 'a Tensor.t -> {s : real Tensor.t, u : 'a Tensor.t, vh : 'a Tensor.t}` |
| val | [`svd2x2`](../sig/LAPACK.md#val-svd2x2) | `real * real * real * real -> {s1 : real, s2 : real, u : real * real * real * real, vt : real * real * real * real}` |
| val | [`svd3x3`](../sig/LAPACK.md#val-svd3x3) | `real Tensor.t -> {s : real * real * real, u : real Tensor.t, vt : real Tensor.t}` |
| val | [`svdvals`](../sig/LAPACK.md#val-svdvals) | `'a Tensor.t -> real Tensor.t` |
| val | [`syevr`](../sig/LAPACK.md#val-syevr) | `{abstol : real option, range : eig_range, uplo : uplo} -> 'a Tensor.t -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | [`syevx`](../sig/LAPACK.md#val-syevx) | `{abstol : real option, range : eig_range, uplo : uplo} -> 'a Tensor.t -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | [`sylvester`](../sig/LAPACK.md#val-sylvester) | `'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`symBandedToFull`](../sig/LAPACK.md#val-symbandedtofull) | `{kind : pack_kind} -> {data : 'a Tensor.t, k : int, n : int, uplo : Blas.uplo} -> 'a Tensor.t` |
| val | [`sysvx`](../sig/LAPACK.md#val-sysvx) | `{uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result` |
| val | [`tgsenComplex`](../sig/LAPACK.md#val-tgsencomplex) | `{aa : {im : real, re : real} Tensor.t, bb : {im : real, re : real} Tensor.t, q : {im : real, re : real} Tensor.t, select : {im : real, re : real} * {im : real, re : real} -> bool, z : {im : real, re : real} Tensor.t} -> {aa : {im : real, re : real} Tensor.t, alpha : {im : real, re : real} Tensor.t, bb : {im : real, re : real} Tensor.t, beta : {im : real, re : real} Tensor.t, m : int, pl : real, pr : real, q : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t}` |
| val | [`tgsenReal`](../sig/LAPACK.md#val-tgsenreal) | `{aa : real Tensor.t, bb : real Tensor.t, q : real Tensor.t, select : {im : real, re : real} * real -> bool, z : real Tensor.t} -> {aa : real Tensor.t, alpha : {im : real, re : real} Tensor.t, bb : real Tensor.t, beta : real Tensor.t, m : int, pl : real, pr : real, q : real Tensor.t, z : real Tensor.t}` |
| val | [`trsenComplex`](../sig/LAPACK.md#val-trsencomplex) | `{select : {im : real, re : real} -> bool, t : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t} -> {m : int, s : real, sep : real, t : {im : real, re : real} Tensor.t, values : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t}` |
| val | [`trsenReal`](../sig/LAPACK.md#val-trsenreal) | `{select : {im : real, re : real} -> bool, t : real Tensor.t, z : real Tensor.t} -> {m : int, s : real, sep : real, t : real Tensor.t, values : {im : real, re : real} Tensor.t, z : real Tensor.t}` |
| val | [`trsnaComplex`](../sig/LAPACK.md#val-trsnacomplex) | `{t : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t} -> {s : real Tensor.t, sep : real Tensor.t}` |
| val | [`trsnaReal`](../sig/LAPACK.md#val-trsnareal) | `{t : real Tensor.t, z : real Tensor.t} -> {s : real Tensor.t, sep : real Tensor.t}` |
| val | [`withBackend`](../sig/LAPACK.md#val-withbackend) | `backend -> (unit -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/tensor/lapack.sml; do not edit.</sub>
