# signature LAPACK

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **LAPACK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 64 of 64 entries documented |
| Tests | not listed |
| Source | [lib/tensor/lapack\_sig.sml](../../../../lib/tensor/lapack_sig.sml) |

## Synopsis

```sml
signature LAPACK
structure Lapack :> LAPACK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Lapack`](../str/Lapack.md) | Pure-SML dense linear algebra across `F64`, `F32`, `C128`, `C64` with batched 3D+ leading-dimension dispatch and pluggable `LAPACK_BACKEND` hooks. | [lib/tensor/lapack.sml](../../../../lib/tensor/lapack.sml) |

Pure-SML dense linear algebra across `F64`, `F32`, `C128`, `C64` with
batched 3D+ leading-dimension dispatch and pluggable `LAPACK_BACKEND` hooks.

External equivalents: LAPACK (`dgetrf`/`dpotrf`/`dsytrf`/`dgeqrf`/`dgeqp3`/
`dgtsv`/`dptsv`/`dgbtrf` \+ `s`/`z`/`c`), NumPy numpy.linalg,
SciPy scipy.linalg, Julia `LinearAlgebra`, Eigen.

## Contents

[LU, Cholesky, Bunch-Kaufman LDL^T, Banded &amp; Tridiagonal](#lu-cholesky-bunch-kaufman-ldlt-banded--tridiagonal) &middot;
[Orthogonal Factorizations (QR, Pivoted QR, LQ, RQ)](#orthogonal-factorizations-qr-pivoted-qr-lq-rq) &middot;
[SVD, Pseudoinverse, Rank, Condition Number &amp; Least Squares](#svd-pseudoinverse-rank-condition-number--least-squares) &middot;
[Symmetric / Hermitian &amp; Generalized Symmetric EVD](#symmetric--hermitian--generalized-symmetric-evd) &middot;
[General Non-Symmetric Schur (\`gees\`) &amp; EVD (\`geev\`)](#general-non-symmetric-schur-gees--evd-geev) &middot;
[Generalized Non-Symmetric Schur/QZ (\`gges\`) &amp; EVD (\`ggev\`)](#generalized-non-symmetric-schurqz-gges--evd-ggev) &middot;
[Matrix Functions &amp; Matrix Equations](#matrix-functions--matrix-equations)

## Interface

<pre>
signature LAPACK =
sig
  datatype <a href="#type-uplo">uplo</a> =
      <a href="#con-upper">Upper</a>
    | <a href="#con-lower">Lower</a>
  datatype <a href="#type-qr_mode">qr_mode</a> =
      <a href="#con-qrreduced">QrReduced</a>
    | <a href="#con-qrcomplete">QrComplete</a>
    | <a href="#con-qrronly">QrROnly</a>
  datatype <a href="#type-svd_mode">svd_mode</a> =
      <a href="#con-svdreduced">SvdReduced</a>
    | <a href="#con-svdfull">SvdFull</a>
  datatype <a href="#type-svd_algo">svd_algo</a> =
      <a href="#con-svdbidiagqr">SvdBidiagQr</a>
    | <a href="#con-svdjacobi">SvdJacobi</a>
  datatype <a href="#type-gen_eig_type">gen_eig_type</a> =
      <a href="#con-axeqlambdabx">AxEqLambdaBx</a>
    | <a href="#con-abxeqlambdax">ABxEqLambdaX</a>
    | <a href="#con-baxeqlambdax">BAxEqLambdaX</a>
  datatype <a href="#type-matrix_norm">matrix_norm</a> =
      <a href="#con-normfro">NormFro</a>
    | <a href="#con-normone">NormOne</a>
    | <a href="#con-norminf">NormInf</a>
    | <a href="#con-normtwo">NormTwo</a>
    | <a href="#con-normnuclear">NormNuclear</a>
  type <a href="#type-backend">backend</a> = {
    <a href="#fld-backend.name">name</a> : string,
    <a href="#fld-backend.mindim">minDim</a> : int,
    <a href="#fld-backend.dgetrf">dgetrf</a> : (Tensor.f64 -&gt; {p : Tensor.i64, l : Tensor.f64, u : Tensor.f64}) option,
    <a href="#fld-backend.dpotrf">dpotrf</a> : (uplo * Tensor.f64 -&gt; Tensor.f64) option,
    <a href="#fld-backend.dgeqrf">dgeqrf</a> : (qr_mode * Tensor.f64 -&gt; {q : Tensor.f64, r : Tensor.f64}) option,
    <a href="#fld-backend.dgesvd">dgesvd</a> : (svd_mode * Tensor.f64 -&gt; {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64}) option,
    <a href="#fld-backend.dsyevd">dsyevd</a> : (uplo * Tensor.f64 -&gt; {values : Tensor.f64, vectors : Tensor.f64}) option,
    <a href="#fld-backend.dgees">dgees</a> : (Tensor.f64 -&gt; {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128}) option,
    <a href="#fld-backend.dgeev">dgeev</a> : (Tensor.f64 -&gt; {values : Tensor.c128, vectors : Tensor.c128}) option,
    <a href="#fld-backend.dgges">dgges</a> : (Tensor.f64 * Tensor.f64 -&gt; {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64, alpha : Tensor.c128, beta : Tensor.f64}) option,
    <a href="#fld-backend.dggev">dggev</a> : (Tensor.f64 * Tensor.f64 -&gt; {alpha : Tensor.c128, beta : Tensor.f64, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}) option,
    <a href="#fld-backend.zgesvd">zgesvd</a> : (svd_mode * Tensor.c128 -&gt; {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128}) option,
    <a href="#fld-backend.zheevd">zheevd</a> : (uplo * Tensor.c128 -&gt; {values : Tensor.f64, vectors : Tensor.c128}) option,
    <a href="#fld-backend.zgeev">zgeev</a> : (Tensor.c128 -&gt; {values : Tensor.c128, vectors : Tensor.c128}) option
  }
  val <a href="#val-purebackend">pureBackend</a> : backend
  val <a href="#val-currentbackend">currentBackend</a> : unit -&gt; backend
  val <a href="#val-registerbackend">registerBackend</a> : backend -&gt; unit
  val <a href="#val-withbackend">withBackend</a> : backend -&gt; (unit -&gt; 'a) -&gt; 'a
  val <a href="#val-lu">lu</a> : 'a Tensor.t -&gt; {<a href="#fld-lu.p">p</a> : Tensor.i64, <a href="#fld-lu.l">l</a> : 'a Tensor.t, <a href="#fld-lu.u">u</a> : 'a Tensor.t}
  val <a href="#val-solve">solve</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-inv">inv</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-det">det</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-slogdet">slogdet</a> : 'a Tensor.t -&gt; {<a href="#fld-slogdet.sign">sign</a> : 'a Tensor.t, <a href="#fld-slogdet.logabsdet">logabsdet</a> : Tensor.f64}
  val <a href="#val-cholesky">cholesky</a> : {<a href="#fld-cholesky.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-choleskysolve">choleskySolve</a> : {<a href="#fld-choleskysolve.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-choleskyinv">choleskyInv</a> : {<a href="#fld-choleskyinv.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-ldlt">ldlt</a> : {<a href="#fld-ldlt.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; {l : 'a Tensor.t, d : 'a Tensor.t, perm : Tensor.i64}
  val <a href="#val-solvetriangular">solveTriangular</a> : {<a href="#fld-solvetriangular.uplo">uplo</a> : uplo, <a href="#fld-solvetriangular.trans">trans</a> : Blas.trans, <a href="#fld-solvetriangular.unitdiag">unitDiag</a> : bool} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-solvetridiagonal">solveTridiagonal</a> : {<a href="#fld-solvetridiagonal.lower">lower</a> : 'a Tensor.t, <a href="#fld-solvetridiagonal.diag">diag</a> : 'a Tensor.t, <a href="#fld-solvetridiagonal.upper">upper</a> : 'a Tensor.t, <a href="#fld-solvetridiagonal.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-solvespdtridiagonal">solveSpdTridiagonal</a> : {<a href="#fld-solvespdtridiagonal.diag">diag</a> : 'a Tensor.t, <a href="#fld-solvespdtridiagonal.offdiag">offDiag</a> : 'a Tensor.t, <a href="#fld-solvespdtridiagonal.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-solvebanded">solveBanded</a> : {<a href="#fld-solvebanded.kl">kl</a> : int, <a href="#fld-solvebanded.ku">ku</a> : int, <a href="#fld-solvebanded.ab">ab</a> : 'a Tensor.t, <a href="#fld-solvebanded.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-qr">qr</a> : {<a href="#fld-qr.mode">mode</a> : qr_mode} -&gt; 'a Tensor.t -&gt; {q : 'a Tensor.t, r : 'a Tensor.t}
  val <a href="#val-qrpivoted">qrPivoted</a> : {<a href="#fld-qrpivoted.mode">mode</a> : qr_mode} -&gt; 'a Tensor.t -&gt; {q : 'a Tensor.t, r : 'a Tensor.t, perm : Tensor.i64}
  val <a href="#val-lq">lq</a> : {<a href="#fld-lq.mode">mode</a> : qr_mode} -&gt; 'a Tensor.t -&gt; {l : 'a Tensor.t, q : 'a Tensor.t}
  val <a href="#val-rq">rq</a> : {<a href="#fld-rq.mode">mode</a> : qr_mode} -&gt; 'a Tensor.t -&gt; {r : 'a Tensor.t, q : 'a Tensor.t}
  val <a href="#val-svd2x2">svd2x2</a> : (real * real * real * real) -&gt; {
    <a href="#fld-svd2x2.u">u</a> : real * real * real * real,
    <a href="#fld-svd2x2.s1">s1</a> : real,
    <a href="#fld-svd2x2.s2">s2</a> : real,
    <a href="#fld-svd2x2.vt">vt</a> : real * real * real * real
  }
  val <a href="#val-svd3x3">svd3x3</a> : Tensor.f64 -&gt; {
    <a href="#fld-svd3x3.u">u</a> : Tensor.f64,
    <a href="#fld-svd3x3.s">s</a> : real * real * real,
    <a href="#fld-svd3x3.vt">vt</a> : Tensor.f64
  }
  val <a href="#val-svd">svd</a> : {<a href="#fld-svd.mode">mode</a> : svd_mode, <a href="#fld-svd.algo">algo</a> : svd_algo} -&gt; 'a Tensor.t -&gt; {u : 'a Tensor.t, s : Tensor.f64, vh : 'a Tensor.t}
  val <a href="#val-svdvals">svdvals</a> : 'a Tensor.t -&gt; Tensor.f64
  val <a href="#val-pinv">pinv</a> : {<a href="#fld-pinv.rcond">rcond</a> : real option} -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-matrixrank">matrixRank</a> : {<a href="#fld-matrixrank.tol">tol</a> : real option} -&gt; 'a Tensor.t -&gt; Tensor.i64
  val <a href="#val-cond">cond</a> : {<a href="#fld-cond.norm">norm</a> : matrix_norm} -&gt; 'a Tensor.t -&gt; Tensor.f64
  val <a href="#val-matrixnorm">matrixNorm</a> : matrix_norm -&gt; 'a Tensor.t -&gt; Tensor.f64
  val <a href="#val-lstsq">lstsq</a> : {<a href="#fld-lstsq.rcond">rcond</a> : real option} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; {
    solution : 'a Tensor.t,
    residuals : Tensor.f64,
    rank : Tensor.i64,
    singularValues : Tensor.f64
  }
  val <a href="#val-eigh">eigh</a> : {<a href="#fld-eigh.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; {values : Tensor.f64, vectors : 'a Tensor.t}
  val <a href="#val-eigvalsh">eigvalsh</a> : {<a href="#fld-eigvalsh.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; Tensor.f64
  val <a href="#val-eighgen">eighGen</a> : {<a href="#fld-eighgen.uplo">uplo</a> : uplo, <a href="#fld-eighgen.itype">itype</a> : gen_eig_type} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; {
    values : Tensor.f64,
    vectors : 'a Tensor.t
  }
  val <a href="#val-schurreal">schurReal</a> : Tensor.f64 -&gt; {<a href="#fld-schurreal.t">t</a> : Tensor.f64, <a href="#fld-schurreal.z">z</a> : Tensor.f64, <a href="#fld-schurreal.values">values</a> : Tensor.c128}
  val <a href="#val-schurcomplex">schurComplex</a> : Tensor.c128 -&gt; {<a href="#fld-schurcomplex.t">t</a> : Tensor.c128, <a href="#fld-schurcomplex.z">z</a> : Tensor.c128, <a href="#fld-schurcomplex.values">values</a> : Tensor.c128}
  val <a href="#val-schurf32">schurF32</a> : Tensor.f32 -&gt; {<a href="#fld-schurf32.t">t</a> : Tensor.f32, <a href="#fld-schurf32.z">z</a> : Tensor.f32, <a href="#fld-schurf32.values">values</a> : Tensor.c64}
  val <a href="#val-schurc64">schurC64</a> : Tensor.c64 -&gt; {<a href="#fld-schurc64.t">t</a> : Tensor.c64, <a href="#fld-schurc64.z">z</a> : Tensor.c64, <a href="#fld-schurc64.values">values</a> : Tensor.c64}
  val <a href="#val-eig">eig</a> : Tensor.f64 -&gt; {<a href="#fld-eig.values">values</a> : Tensor.c128, <a href="#fld-eig.vectors">vectors</a> : Tensor.c128}
  val <a href="#val-eigvals">eigvals</a> : Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-eigcomplex">eigComplex</a> : Tensor.c128 -&gt; {<a href="#fld-eigcomplex.values">values</a> : Tensor.c128, <a href="#fld-eigcomplex.vectors">vectors</a> : Tensor.c128}
  val <a href="#val-eigvalscomplex">eigvalsComplex</a> : Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-eigf32">eigF32</a> : Tensor.f32 -&gt; {<a href="#fld-eigf32.values">values</a> : Tensor.c64, <a href="#fld-eigf32.vectors">vectors</a> : Tensor.c64}
  val <a href="#val-eigc64">eigC64</a> : Tensor.c64 -&gt; {<a href="#fld-eigc64.values">values</a> : Tensor.c64, <a href="#fld-eigc64.vectors">vectors</a> : Tensor.c64}
  val <a href="#val-qzreal">qzReal</a> : Tensor.f64 * Tensor.f64 -&gt; {
    <a href="#fld-qzreal.aa">aa</a> : Tensor.f64, <a href="#fld-qzreal.bb">bb</a> : Tensor.f64, <a href="#fld-qzreal.q">q</a> : Tensor.f64, <a href="#fld-qzreal.z">z</a> : Tensor.f64,
    <a href="#fld-qzreal.alpha">alpha</a> : Tensor.c128, <a href="#fld-qzreal.beta">beta</a> : Tensor.f64
  }
  val <a href="#val-qzcomplex">qzComplex</a> : Tensor.c128 * Tensor.c128 -&gt; {
    <a href="#fld-qzcomplex.aa">aa</a> : Tensor.c128, <a href="#fld-qzcomplex.bb">bb</a> : Tensor.c128, <a href="#fld-qzcomplex.q">q</a> : Tensor.c128, <a href="#fld-qzcomplex.z">z</a> : Tensor.c128,
    <a href="#fld-qzcomplex.alpha">alpha</a> : Tensor.c128, <a href="#fld-qzcomplex.beta">beta</a> : Tensor.c128
  }
  val <a href="#val-eiggen">eigGen</a> : Tensor.f64 * Tensor.f64 -&gt; {
    <a href="#fld-eiggen.alpha">alpha</a> : Tensor.c128, <a href="#fld-eiggen.beta">beta</a> : Tensor.f64,
    <a href="#fld-eiggen.rightvectors">rightVectors</a> : Tensor.c128, <a href="#fld-eiggen.leftvectors">leftVectors</a> : Tensor.c128 option
  }
  val <a href="#val-eiggencomplex">eigGenComplex</a> : Tensor.c128 * Tensor.c128 -&gt; {
    <a href="#fld-eiggencomplex.alpha">alpha</a> : Tensor.c128, <a href="#fld-eiggencomplex.beta">beta</a> : Tensor.c128,
    <a href="#fld-eiggencomplex.rightvectors">rightVectors</a> : Tensor.c128, <a href="#fld-eiggencomplex.leftvectors">leftVectors</a> : Tensor.c128 option
  }
  val <a href="#val-expm">expm</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-logm">logm</a> : Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-logmreal">logmReal</a> : Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-sqrtm">sqrtm</a> : Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-sqrtmreal">sqrtmReal</a> : Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-matrixpower">matrixPower</a> : 'a Tensor.t * int -&gt; 'a Tensor.t
  val <a href="#val-polar">polar</a> : {<a href="#fld-polar.side">side</a> : Blas.side} -&gt; 'a Tensor.t -&gt; {u : 'a Tensor.t, p : 'a Tensor.t}
  val <a href="#val-sylvester">sylvester</a> : 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-lyapunovcontinuous">lyapunovContinuous</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-lyapunovdiscrete">lyapunovDiscrete</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
end
</pre>

### <a name="type-uplo"></a>`uplo`

```sml
datatype uplo =
    Upper
  | Lower
```

Triangle selector for Cholesky, Bunch-Kaufman, and triangular solvers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-upper"></a>`Upper` |  | Use the upper triangular part of the matrix. |
| <a name="con-lower"></a>`Lower` |  | Use the lower triangular part of the matrix. |

### <a name="type-qr_mode"></a>`qr_mode`

```sml
datatype qr_mode =
    QrReduced
  | QrComplete
  | QrROnly
```

Output size mode for QR, pivoted QR, LQ, and RQ factorizations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-qrreduced"></a>`QrReduced` |  | Economy factorization: `Q` is `[m, min(m,n)]`, `R` is `[min(m,n), n]`. |
| <a name="con-qrcomplete"></a>`QrComplete` |  | Full factorization: `Q` is `[m, m]`, `R` is `[m, n]`. |
| <a name="con-qrronly"></a>`QrROnly` |  | Only compute `R` (`Q` is returned as empty `[0, 0]`). |

### <a name="type-svd_mode"></a>`svd_mode`

```sml
datatype svd_mode =
    SvdReduced
  | SvdFull
```

Output size mode for singular value decomposition ([`svd`](#val-svd)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-svdreduced"></a>`SvdReduced` |  | Economy SVD: `U` is `[m, k]`, `Vh` is `[k, n]` with `k = min(m, n)`. |
| <a name="con-svdfull"></a>`SvdFull` |  | Full SVD: `U` is `[m, m]`, `Vh` is `[n, n]`. |

### <a name="type-svd_algo"></a>`svd_algo`

```sml
datatype svd_algo =
    SvdBidiagQr
  | SvdJacobi
```

Algorithm selector for singular value decomposition ([`svd`](#val-svd)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-svdbidiagqr"></a>`SvdBidiagQr` |  | Golub-Kahan-Reinsch bidiagonalization + implicit zero-shift QR. |
| <a name="con-svdjacobi"></a>`SvdJacobi` |  | One-sided Jacobi SVD for high relative accuracy on tiny singular values. |

### <a name="type-gen_eig_type"></a>`gen_eig_type`

```sml
datatype gen_eig_type =
    AxEqLambdaBx
  | ABxEqLambdaX
  | BAxEqLambdaX
```

Generalized symmetric/Hermitian eigenvalue problem formulation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-axeqlambdabx"></a>`AxEqLambdaBx` |  | `A x = lambda B x`. |
| <a name="con-abxeqlambdax"></a>`ABxEqLambdaX` |  | `A B x = lambda x`. |
| <a name="con-baxeqlambdax"></a>`BAxEqLambdaX` |  | `B A x = lambda x`. |

### <a name="type-matrix_norm"></a>`matrix_norm`

```sml
datatype matrix_norm =
    NormFro
  | NormOne
  | NormInf
  | NormTwo
  | NormNuclear
```

Matrix norm selector for [`matrixNorm`](#val-matrixnorm) and [`cond`](#val-cond).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-normfro"></a>`NormFro` |  | Frobenius norm `\|\|A\|\|_F`. |
| <a name="con-normone"></a>`NormOne` |  | Maximum absolute column sum `\|\|A\|\|_1`. |
| <a name="con-norminf"></a>`NormInf` |  | Maximum absolute row sum `\|\|A\|\|_inf`. |
| <a name="con-normtwo"></a>`NormTwo` |  | Spectral 2-norm `sigma_max(A)`. |
| <a name="con-normnuclear"></a>`NormNuclear` |  | Nuclear (trace) norm `sum sigma_i(A)`. |

### <a name="type-backend"></a>`backend`

```sml
type backend = {
  name : string,
  minDim : int,
  dgetrf : (Tensor.f64 -> {p : Tensor.i64, l : Tensor.f64, u : Tensor.f64}) option,
  dpotrf : (uplo * Tensor.f64 -> Tensor.f64) option,
  dgeqrf : (qr_mode * Tensor.f64 -> {q : Tensor.f64, r : Tensor.f64}) option,
  dgesvd : (svd_mode * Tensor.f64 -> {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64}) option,
  dsyevd : (uplo * Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}) option,
  dgees : (Tensor.f64 -> {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128}) option,
  dgeev : (Tensor.f64 -> {values : Tensor.c128, vectors : Tensor.c128}) option,
  dgges : (Tensor.f64 * Tensor.f64 -> {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64, alpha : Tensor.c128, beta : Tensor.f64}) option,
  dggev : (Tensor.f64 * Tensor.f64 -> {alpha : Tensor.c128, beta : Tensor.f64, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}) option,
  zgesvd : (svd_mode * Tensor.c128 -> {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128}) option,
  zheevd : (uplo * Tensor.c128 -> {values : Tensor.f64, vectors : Tensor.c128}) option,
  zgeev : (Tensor.c128 -> {values : Tensor.c128, vectors : Tensor.c128}) option
}
```

Pluggable LAPACK backend hooks for future native FFI (`lib/tensor/blas`).

Each optional callback operates on a single 2-D matrix; `NONE` falls back
to the pure-SML implementation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-backend.name"></a>`name` | `string` |  |
| <a name="fld-backend.mindim"></a>`minDim` | `int` |  |
| <a name="fld-backend.dgetrf"></a>`dgetrf` | `(Tensor.f64 -> {p : Tensor.i64, l : Tensor.f64, u : Tensor.f64}) option` |  |
| <a name="fld-backend.dpotrf"></a>`dpotrf` | `(uplo * Tensor.f64 -> Tensor.f64) option` |  |
| <a name="fld-backend.dgeqrf"></a>`dgeqrf` | `(qr_mode * Tensor.f64 -> {q : Tensor.f64, r : Tensor.f64}) option` |  |
| <a name="fld-backend.dgesvd"></a>`dgesvd` | `(svd_mode * Tensor.f64 -> {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64}) option` |  |
| <a name="fld-backend.dsyevd"></a>`dsyevd` | `(uplo * Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}) option` |  |
| <a name="fld-backend.dgees"></a>`dgees` | `(Tensor.f64 -> {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128}) option` |  |
| <a name="fld-backend.dgeev"></a>`dgeev` | `(Tensor.f64 -> {values : Tensor.c128, vectors : Tensor.c128}) option` |  |
| <a name="fld-backend.dgges"></a>`dgges` | `(Tensor.f64 * Tensor.f64 -> {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64, alpha : Tensor.c128, beta : Tensor.f64}) option` |  |
| <a name="fld-backend.dggev"></a>`dggev` | `(Tensor.f64 * Tensor.f64 -> {alpha : Tensor.c128, beta : Tensor.f64, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}) option` |  |
| <a name="fld-backend.zgesvd"></a>`zgesvd` | `(svd_mode * Tensor.c128 -> {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128}) option` |  |
| <a name="fld-backend.zheevd"></a>`zheevd` | `(uplo * Tensor.c128 -> {values : Tensor.f64, vectors : Tensor.c128}) option` |  |
| <a name="fld-backend.zgeev"></a>`zgeev` | `(Tensor.c128 -> {values : Tensor.c128, vectors : Tensor.c128}) option` |  |

### <a name="val-purebackend"></a>`pureBackend`

```sml
val pureBackend : backend
```

Built-in pure-SML LAPACK backend.

### <a name="val-currentbackend"></a>`currentBackend`

```sml
val currentBackend : unit -> backend
```

`currentBackend ()` returns the currently active LAPACK backend.

### <a name="val-registerbackend"></a>`registerBackend`

```sml
val registerBackend : backend -> unit
```

`registerBackend b` sets the global active LAPACK backend to `b`.

### <a name="val-withbackend"></a>`withBackend`

```sml
val withBackend : backend -> (unit -> 'a) -> 'a
```

`withBackend b f` runs `f ()` with backend `b` and restores the prior backend on return or raise.

## LU, Cholesky, Bunch-Kaufman LDL^T, Banded &amp; Tridiagonal

### <a name="val-lu"></a>`lu`

```sml
val lu : 'a Tensor.t -> {p : Tensor.i64, l : 'a Tensor.t, u : 'a Tensor.t}
```

`lu a` computes partial-pivoted LU factorization `A[..., p, :] = L @ U`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lu.p"></a>`p` | `Tensor.i64` |  |
| <a name="fld-lu.l"></a>`l` | `'a Tensor.t` |  |
| <a name="fld-lu.u"></a>`u` | `'a Tensor.t` |  |

### <a name="val-solve"></a>`solve`

```sml
val solve : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`solve (a, b)` solves linear system `A @ X = B` via LU with partial pivoting.

### <a name="val-inv"></a>`inv`

```sml
val inv : 'a Tensor.t -> 'a Tensor.t
```

`inv a` computes the matrix inverse `A^-1` via LU factorization.

### <a name="val-det"></a>`det`

```sml
val det : 'a Tensor.t -> 'a Tensor.t
```

`det a` computes the determinant of square or batched matrices `a`.

### <a name="val-slogdet"></a>`slogdet`

```sml
val slogdet : 'a Tensor.t -> {sign : 'a Tensor.t, logabsdet : Tensor.f64}
```

`slogdet a` returns overflow-safe `{sign, logabsdet}` of `det a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slogdet.sign"></a>`sign` | `'a Tensor.t` |  |
| <a name="fld-slogdet.logabsdet"></a>`logabsdet` | `Tensor.f64` |  |

### <a name="val-cholesky"></a>`cholesky`

```sml
val cholesky : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t
```

`cholesky {uplo} a` computes the Cholesky factor (`L` for [`Lower`](#con-lower), `U` for [`Upper`](#con-upper)) of SPD/HPD `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cholesky.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-choleskysolve"></a>`choleskySolve`

```sml
val choleskySolve : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`choleskySolve {uplo} (factor, b)` solves `A @ X = B` given Cholesky factor `factor`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-choleskysolve.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-choleskyinv"></a>`choleskyInv`

```sml
val choleskyInv : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t
```

`choleskyInv {uplo} factor` computes `A^-1` given Cholesky factor `factor`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-choleskyinv.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-ldlt"></a>`ldlt`

```sml
val ldlt : {uplo : uplo} -> 'a Tensor.t -> {l : 'a Tensor.t, d : 'a Tensor.t, perm : Tensor.i64}
```

`ldlt {uplo} a` computes Bunch-Kaufman factorization `A[..., perm, perm] = L @ D @ L^H`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ldlt.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-solvetriangular"></a>`solveTriangular`

```sml
val solveTriangular : {uplo : uplo, trans : Blas.trans, unitDiag : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`solveTriangular {uplo, trans, unitDiag} (a, b)` solves triangular system `op(A) @ X = B`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvetriangular.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-solvetriangular.trans"></a>`trans` | `Blas.trans` |  |
| <a name="fld-solvetriangular.unitdiag"></a>`unitDiag` | `bool` |  |

### <a name="val-solvetridiagonal"></a>`solveTridiagonal`

```sml
val solveTridiagonal : {lower : 'a Tensor.t, diag : 'a Tensor.t, upper : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`solveTridiagonal {lower, diag, upper, rhs}` solves general tridiagonal systems in O(n).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvetridiagonal.lower"></a>`lower` | `'a Tensor.t` |  |
| <a name="fld-solvetridiagonal.diag"></a>`diag` | `'a Tensor.t` |  |
| <a name="fld-solvetridiagonal.upper"></a>`upper` | `'a Tensor.t` |  |
| <a name="fld-solvetridiagonal.rhs"></a>`rhs` | `'a Tensor.t` |  |

### <a name="val-solvespdtridiagonal"></a>`solveSpdTridiagonal`

```sml
val solveSpdTridiagonal : {diag : 'a Tensor.t, offDiag : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`solveSpdTridiagonal {diag, offDiag, rhs}` solves SPD/HPD tridiagonal systems via O(n) LDL^H.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvespdtridiagonal.diag"></a>`diag` | `'a Tensor.t` |  |
| <a name="fld-solvespdtridiagonal.offdiag"></a>`offDiag` | `'a Tensor.t` |  |
| <a name="fld-solvespdtridiagonal.rhs"></a>`rhs` | `'a Tensor.t` |  |

### <a name="val-solvebanded"></a>`solveBanded`

```sml
val solveBanded : {kl : int, ku : int, ab : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`solveBanded {kl, ku, ab, rhs}` solves banded system stored in `[..., kl + ku + 1, n]` format.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvebanded.kl"></a>`kl` | `int` |  |
| <a name="fld-solvebanded.ku"></a>`ku` | `int` |  |
| <a name="fld-solvebanded.ab"></a>`ab` | `'a Tensor.t` |  |
| <a name="fld-solvebanded.rhs"></a>`rhs` | `'a Tensor.t` |  |

## Orthogonal Factorizations (QR, Pivoted QR, LQ, RQ)

### <a name="val-qr"></a>`qr`

```sml
val qr : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}
```

`qr {mode} a` computes blocked Householder WY QR factorization `A = Q @ R`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qr.mode"></a>`mode` | `qr_mode` |  |

### <a name="val-qrpivoted"></a>`qrPivoted`

```sml
val qrPivoted : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, perm : Tensor.i64}
```

`qrPivoted {mode} a` computes column-pivoted QR factorization `A[..., :, perm] = Q @ R`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qrpivoted.mode"></a>`mode` | `qr_mode` |  |

### <a name="val-lq"></a>`lq`

```sml
val lq : {mode : qr_mode} -> 'a Tensor.t -> {l : 'a Tensor.t, q : 'a Tensor.t}
```

`lq {mode} a` computes LQ factorization `A = L @ Q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lq.mode"></a>`mode` | `qr_mode` |  |

### <a name="val-rq"></a>`rq`

```sml
val rq : {mode : qr_mode} -> 'a Tensor.t -> {r : 'a Tensor.t, q : 'a Tensor.t}
```

`rq {mode} a` computes RQ factorization `A = R @ Q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rq.mode"></a>`mode` | `qr_mode` |  |

## SVD, Pseudoinverse, Rank, Condition Number &amp; Least Squares

### <a name="val-svd2x2"></a>`svd2x2`

```sml
val svd2x2 : (real * real * real * real) -> {
  u : real * real * real * real,
  s1 : real,
  s2 : real,
  vt : real * real * real * real
}
```

`svd2x2 (a, b, c, d)` computes exact 2x2 real SVD `U * diag(s1, s2) * V^T` with `s1 >= s2 >= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svd2x2.u"></a>`u` | `real * real * real * real` |  |
| <a name="fld-svd2x2.s1"></a>`s1` | `real` |  |
| <a name="fld-svd2x2.s2"></a>`s2` | `real` |  |
| <a name="fld-svd2x2.vt"></a>`vt` | `real * real * real * real` |  |

### <a name="val-svd3x3"></a>`svd3x3`

```sml
val svd3x3 : Tensor.f64 -> {
  u : Tensor.f64,
  s : real * real * real,
  vt : Tensor.f64
}
```

`svd3x3 a` computes exact-shape 3x3 real SVD `U * diag(s1, s2, s3) * V^T` with `s1 >= s2 >= s3 >= 0.0`.

**Raises** [`TensorError.TensorError`](../sig/TENSOR_ERROR.md#exn-tensorerror) with `ShapeMismatch` if `a` does not have shape `[3, 3]`, or `NonFiniteInput` if any entry is non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svd3x3.u"></a>`u` | `Tensor.f64` |  |
| <a name="fld-svd3x3.s"></a>`s` | `real * real * real` |  |
| <a name="fld-svd3x3.vt"></a>`vt` | `Tensor.f64` |  |

### <a name="val-svd"></a>`svd`

```sml
val svd : {mode : svd_mode, algo : svd_algo} -> 'a Tensor.t -> {u : 'a Tensor.t, s : Tensor.f64, vh : 'a Tensor.t}
```

`svd {mode, algo} a` computes singular value decomposition `A = U @ diag(s) @ V^H`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svd.mode"></a>`mode` | `svd_mode` |  |
| <a name="fld-svd.algo"></a>`algo` | `svd_algo` |  |

### <a name="val-svdvals"></a>`svdvals`

```sml
val svdvals : 'a Tensor.t -> Tensor.f64
```

`svdvals a` computes descending non-negative singular values of `a` without vectors.

### <a name="val-pinv"></a>`pinv`

```sml
val pinv : {rcond : real option} -> 'a Tensor.t -> 'a Tensor.t
```

`pinv {rcond} a` computes the Moore-Penrose pseudoinverse `A^+` via SVD truncation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pinv.rcond"></a>`rcond` | `real option` |  |

### <a name="val-matrixrank"></a>`matrixRank`

```sml
val matrixRank : {tol : real option} -> 'a Tensor.t -> Tensor.i64
```

`matrixRank {tol} a` computes numerical matrix rank from singular values above `tol`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matrixrank.tol"></a>`tol` | `real option` |  |

### <a name="val-cond"></a>`cond`

```sml
val cond : {norm : matrix_norm} -> 'a Tensor.t -> Tensor.f64
```

`cond {norm} a` computes the matrix condition number with respect to `norm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cond.norm"></a>`norm` | `matrix_norm` |  |

### <a name="val-matrixnorm"></a>`matrixNorm`

```sml
val matrixNorm : matrix_norm -> 'a Tensor.t -> Tensor.f64
```

`matrixNorm kind a` computes matrix norm `kind` across the last two axes of `a`.

### <a name="val-lstsq"></a>`lstsq`

```sml
val lstsq : {rcond : real option} -> 'a Tensor.t * 'a Tensor.t -> {
  solution : 'a Tensor.t,
  residuals : Tensor.f64,
  rank : Tensor.i64,
  singularValues : Tensor.f64
}
```

`lstsq {rcond} (a, b)` solves minimum-norm least squares `min ||A @ X - B||_2` via SVD.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lstsq.rcond"></a>`rcond` | `real option` |  |

## Symmetric / Hermitian &amp; Generalized Symmetric EVD

### <a name="val-eigh"></a>`eigh`

```sml
val eigh : {uplo : uplo} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}
```

`eigh {uplo} a` computes ascending eigenvalues and orthonormal eigenvectors of symmetric/Hermitian `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigh.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-eigvalsh"></a>`eigvalsh`

```sml
val eigvalsh : {uplo : uplo} -> 'a Tensor.t -> Tensor.f64
```

`eigvalsh {uplo} a` computes ascending eigenvalues of symmetric/Hermitian `a` without vectors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigvalsh.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-eighgen"></a>`eighGen`

```sml
val eighGen : {uplo : uplo, itype : gen_eig_type} -> 'a Tensor.t * 'a Tensor.t -> {
  values : Tensor.f64,
  vectors : 'a Tensor.t
}
```

`eighGen {uplo, itype} (a, b)` solves generalized symmetric/Hermitian EVD for SPD/HPD `b`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eighgen.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-eighgen.itype"></a>`itype` | `gen_eig_type` |  |

## General Non-Symmetric Schur (\`gees\`) &amp; EVD (\`geev\`)

### <a name="val-schurreal"></a>`schurReal`

```sml
val schurReal : Tensor.f64 -> {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128}
```

`schurReal a` computes real quasi-upper-triangular Schur form `A = Z @ T @ Z^T`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schurreal.t"></a>`t` | `Tensor.f64` |  |
| <a name="fld-schurreal.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-schurreal.values"></a>`values` | `Tensor.c128` |  |

### <a name="val-schurcomplex"></a>`schurComplex`

```sml
val schurComplex : Tensor.c128 -> {t : Tensor.c128, z : Tensor.c128, values : Tensor.c128}
```

`schurComplex a` computes complex upper-triangular Schur form `A = Z @ T @ Z^H`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schurcomplex.t"></a>`t` | `Tensor.c128` |  |
| <a name="fld-schurcomplex.z"></a>`z` | `Tensor.c128` |  |
| <a name="fld-schurcomplex.values"></a>`values` | `Tensor.c128` |  |

### <a name="val-schurf32"></a>`schurF32`

```sml
val schurF32 : Tensor.f32 -> {t : Tensor.f32, z : Tensor.f32, values : Tensor.c64}
```

`schurF32 a` computes single-precision real Schur form `A = Z @ T @ Z^T`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schurf32.t"></a>`t` | `Tensor.f32` |  |
| <a name="fld-schurf32.z"></a>`z` | `Tensor.f32` |  |
| <a name="fld-schurf32.values"></a>`values` | `Tensor.c64` |  |

### <a name="val-schurc64"></a>`schurC64`

```sml
val schurC64 : Tensor.c64 -> {t : Tensor.c64, z : Tensor.c64, values : Tensor.c64}
```

`schurC64 a` computes single-precision complex Schur form `A = Z @ T @ Z^H`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schurc64.t"></a>`t` | `Tensor.c64` |  |
| <a name="fld-schurc64.z"></a>`z` | `Tensor.c64` |  |
| <a name="fld-schurc64.values"></a>`values` | `Tensor.c64` |  |

### <a name="val-eig"></a>`eig`

```sml
val eig : Tensor.f64 -> {values : Tensor.c128, vectors : Tensor.c128}
```

`eig a` computes complex eigenvalues and unit right eigenvectors of real matrix `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eig.values"></a>`values` | `Tensor.c128` |  |
| <a name="fld-eig.vectors"></a>`vectors` | `Tensor.c128` |  |

### <a name="val-eigvals"></a>`eigvals`

```sml
val eigvals : Tensor.f64 -> Tensor.c128
```

`eigvals a` computes complex eigenvalues of real matrix `a` without vectors.

### <a name="val-eigcomplex"></a>`eigComplex`

```sml
val eigComplex : Tensor.c128 -> {values : Tensor.c128, vectors : Tensor.c128}
```

`eigComplex a` computes complex eigenvalues and unit right eigenvectors of `c128` matrix `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigcomplex.values"></a>`values` | `Tensor.c128` |  |
| <a name="fld-eigcomplex.vectors"></a>`vectors` | `Tensor.c128` |  |

### <a name="val-eigvalscomplex"></a>`eigvalsComplex`

```sml
val eigvalsComplex : Tensor.c128 -> Tensor.c128
```

`eigvalsComplex a` computes eigenvalues of `c128` matrix `a` without vectors.

### <a name="val-eigf32"></a>`eigF32`

```sml
val eigF32 : Tensor.f32 -> {values : Tensor.c64, vectors : Tensor.c64}
```

`eigF32 a` computes single-precision complex eigenvalues and eigenvectors of `f32` matrix `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigf32.values"></a>`values` | `Tensor.c64` |  |
| <a name="fld-eigf32.vectors"></a>`vectors` | `Tensor.c64` |  |

### <a name="val-eigc64"></a>`eigC64`

```sml
val eigC64 : Tensor.c64 -> {values : Tensor.c64, vectors : Tensor.c64}
```

`eigC64 a` computes single-precision complex eigenvalues and eigenvectors of `c64` matrix `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigc64.values"></a>`values` | `Tensor.c64` |  |
| <a name="fld-eigc64.vectors"></a>`vectors` | `Tensor.c64` |  |

## Generalized Non-Symmetric Schur/QZ (\`gges\`) &amp; EVD (\`ggev\`)

### <a name="val-qzreal"></a>`qzReal`

```sml
val qzReal : Tensor.f64 * Tensor.f64 -> {
  aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
  alpha : Tensor.c128, beta : Tensor.f64
}
```

`qzReal (a, b)` computes generalized real Schur/QZ decomposition `A = Q @ AA @ Z^T`, `B = Q @ BB @ Z^T`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qzreal.aa"></a>`aa` | `Tensor.f64` |  |
| <a name="fld-qzreal.bb"></a>`bb` | `Tensor.f64` |  |
| <a name="fld-qzreal.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-qzreal.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-qzreal.alpha"></a>`alpha` | `Tensor.c128` |  |
| <a name="fld-qzreal.beta"></a>`beta` | `Tensor.f64` |  |

### <a name="val-qzcomplex"></a>`qzComplex`

```sml
val qzComplex : Tensor.c128 * Tensor.c128 -> {
  aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
  alpha : Tensor.c128, beta : Tensor.c128
}
```

`qzComplex (a, b)` computes generalized complex Schur/QZ decomposition `A = Q @ AA @ Z^H`, `B = Q @ BB @ Z^H`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qzcomplex.aa"></a>`aa` | `Tensor.c128` |  |
| <a name="fld-qzcomplex.bb"></a>`bb` | `Tensor.c128` |  |
| <a name="fld-qzcomplex.q"></a>`q` | `Tensor.c128` |  |
| <a name="fld-qzcomplex.z"></a>`z` | `Tensor.c128` |  |
| <a name="fld-qzcomplex.alpha"></a>`alpha` | `Tensor.c128` |  |
| <a name="fld-qzcomplex.beta"></a>`beta` | `Tensor.c128` |  |

### <a name="val-eiggen"></a>`eigGen`

```sml
val eigGen : Tensor.f64 * Tensor.f64 -> {
  alpha : Tensor.c128, beta : Tensor.f64,
  rightVectors : Tensor.c128, leftVectors : Tensor.c128 option
}
```

`eigGen (a, b)` solves generalized EVD `beta * A @ x = alpha * B @ x` for real pencil `(a, b)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eiggen.alpha"></a>`alpha` | `Tensor.c128` |  |
| <a name="fld-eiggen.beta"></a>`beta` | `Tensor.f64` |  |
| <a name="fld-eiggen.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |
| <a name="fld-eiggen.leftvectors"></a>`leftVectors` | `Tensor.c128 option` |  |

### <a name="val-eiggencomplex"></a>`eigGenComplex`

```sml
val eigGenComplex : Tensor.c128 * Tensor.c128 -> {
  alpha : Tensor.c128, beta : Tensor.c128,
  rightVectors : Tensor.c128, leftVectors : Tensor.c128 option
}
```

`eigGenComplex (a, b)` solves generalized EVD `beta * A @ x = alpha * B @ x` for complex pencil `(a, b)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eiggencomplex.alpha"></a>`alpha` | `Tensor.c128` |  |
| <a name="fld-eiggencomplex.beta"></a>`beta` | `Tensor.c128` |  |
| <a name="fld-eiggencomplex.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |
| <a name="fld-eiggencomplex.leftvectors"></a>`leftVectors` | `Tensor.c128 option` |  |

## Matrix Functions &amp; Matrix Equations

### <a name="val-expm"></a>`expm`

```sml
val expm : 'a Tensor.t -> 'a Tensor.t
```

`expm a` computes matrix exponential `e^A` via Higham scaling-and-squaring Pade approximants.

### <a name="val-logm"></a>`logm`

```sml
val logm : Tensor.c128 -> Tensor.c128
```

`logm a` computes principal complex matrix logarithm `ln(A)` via inverse scaling-and-squaring.

### <a name="val-logmreal"></a>`logmReal`

```sml
val logmReal : Tensor.f64 -> Tensor.c128
```

`logmReal a` computes principal matrix logarithm of real matrix `a` returning `c128`.

### <a name="val-sqrtm"></a>`sqrtm`

```sml
val sqrtm : Tensor.c128 -> Tensor.c128
```

`sqrtm a` computes principal complex matrix square root via Bjorck-Hammarling Schur method.

### <a name="val-sqrtmreal"></a>`sqrtmReal`

```sml
val sqrtmReal : Tensor.f64 -> Tensor.c128
```

`sqrtmReal a` computes principal matrix square root of real matrix `a` returning `c128`.

### <a name="val-matrixpower"></a>`matrixPower`

```sml
val matrixPower : 'a Tensor.t * int -> 'a Tensor.t
```

`matrixPower (a, k)` computes integer matrix power `A^k` (supporting negative `k` via inverse).

### <a name="val-polar"></a>`polar`

```sml
val polar : {side : Blas.side} -> 'a Tensor.t -> {u : 'a Tensor.t, p : 'a Tensor.t}
```

`polar {side} a` computes polar decomposition (`A = U @ P` for `Right`, `P @ U` for `Left`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polar.side"></a>`side` | `Blas.side` |  |

### <a name="val-sylvester"></a>`sylvester`

```sml
val sylvester : 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`sylvester (a, b, c)` solves continuous Sylvester equation `A @ X + X @ B = C` via Bartels-Stewart.

### <a name="val-lyapunovcontinuous"></a>`lyapunovContinuous`

```sml
val lyapunovContinuous : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`lyapunovContinuous (a, q)` solves continuous Lyapunov equation `A @ X + X @ A^H = Q`.

### <a name="val-lyapunovdiscrete"></a>`lyapunovDiscrete`

```sml
val lyapunovDiscrete : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`lyapunovDiscrete (a, q)` solves discrete Lyapunov equation `A @ X @ A^H - X + Q = 0`.

---

<sub>Generated by runedoc from lib/tensor/lapack\_sig.sml; do not edit.</sub>
