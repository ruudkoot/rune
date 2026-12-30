# signature LAPACK

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **LAPACK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 143 of 143 entries documented |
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

**Equivalents** LAPACK (`dgetrf`/`dpotrf`/`dsytrf`/`dgeqrf`/`dgeqp3`/
`dgtsv`/`dptsv`/`dgbtrf` \+ `s`/`z`/`c`), NumPy numpy.linalg,
SciPy scipy.linalg, Julia `LinearAlgebra`, Eigen.

## Contents

[LU, Cholesky, Bunch-Kaufman LDL^T, Banded &amp; Tridiagonal](#lu-cholesky-bunch-kaufman-ldlt-banded--tridiagonal) &middot;
[Orthogonal Factorizations (QR, Pivoted QR, LQ, RQ)](#orthogonal-factorizations-qr-pivoted-qr-lq-rq) &middot;
[SVD, Pseudoinverse, Rank, Condition Number &amp; Least Squares](#svd-pseudoinverse-rank-condition-number--least-squares) &middot;
[Symmetric / Hermitian &amp; Generalized Symmetric EVD](#symmetric--hermitian--generalized-symmetric-evd) &middot;
[General Non-Symmetric Schur (\`gees\`) &amp; EVD (\`geev\`)](#general-non-symmetric-schur-gees--evd-geev) &middot;
[Generalized Non-Symmetric Schur/QZ (\`gges\`) &amp; EVD (\`ggev\`)](#generalized-non-symmetric-schurqz-gges--evd-ggev) &middot;
[Matrix Functions &amp; Matrix Equations](#matrix-functions--matrix-equations) &middot;
[Storage Format Conversions (\`F01\`/\`F07\`)](#storage-format-conversions-f01f07) &middot;
[Banded/Packed Factorizations, Equilibration, Refinement, Toeplitz &amp; Updates (\`F03\`/\`F04\`/\`F05\`/\`F07\`)](#bandedpacked-factorizations-equilibration-refinement-toeplitz--updates-f03f04f05f07) &middot;
[Advanced Least Squares, GSVD, Subset/Banded EVD, Ordered Schur/QZ &amp; QEP/PEP (\`F02\`/\`F08\`)](#advanced-least-squares-gsvd-subsetbanded-evd-ordered-schurqz--qeppep-f02f08) &middot;
[Extended Matrix Functions, Frechet Derivatives &amp; Algebraic Riccati (\`F01\`)](#extended-matrix-functions-frechet-derivatives--algebraic-riccati-f01)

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
  datatype <a href="#type-pack_kind">pack_kind</a> =
      <a href="#con-packtriangular">PackTriangular</a>
    | <a href="#con-packsymmetric">PackSymmetric</a>
    | <a href="#con-packhermitian">PackHermitian</a>
  type 'a <a href="#type-rfp">rfp</a> = {
    <a href="#fld-rfp.transr">transr</a> : Blas.trans,
    <a href="#fld-rfp.uplo">uplo</a> : uplo,
    <a href="#fld-rfp.n">n</a> : int,
    <a href="#fld-rfp.data">data</a> : 'a Tensor.t
  }
  val <a href="#val-fulltopacked">fullToPacked</a> : {<a href="#fld-fulltopacked.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; 'a Blas.packed
  val <a href="#val-packedtofull">packedToFull</a> : {<a href="#fld-packedtofull.kind">kind</a> : pack_kind} -&gt; 'a Blas.packed -&gt; 'a Tensor.t
  val <a href="#val-fulltobanded">fullToBanded</a> : {<a href="#fld-fulltobanded.kl">kl</a> : int, <a href="#fld-fulltobanded.ku">ku</a> : int} -&gt; 'a Tensor.t -&gt; 'a Blas.banded
  val <a href="#val-bandedtofull">bandedToFull</a> : 'a Blas.banded -&gt; 'a Tensor.t
  val <a href="#val-fulltosymbanded">fullToSymBanded</a> : {<a href="#fld-fulltosymbanded.uplo">uplo</a> : uplo, <a href="#fld-fulltosymbanded.k">k</a> : int} -&gt; 'a Tensor.t -&gt; 'a Blas.sym_banded
  val <a href="#val-symbandedtofull">symBandedToFull</a> : {<a href="#fld-symbandedtofull.kind">kind</a> : pack_kind} -&gt; 'a Blas.sym_banded -&gt; 'a Tensor.t
  val <a href="#val-fulltorfp">fullToRfp</a> : {<a href="#fld-fulltorfp.transr">transr</a> : Blas.trans, <a href="#fld-fulltorfp.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; 'a rfp
  val <a href="#val-rfptofull">rfpToFull</a> : {<a href="#fld-rfptofull.kind">kind</a> : pack_kind} -&gt; 'a rfp -&gt; 'a Tensor.t
  type 'a <a href="#type-packed_ldlt">packed_ldlt</a> = {
    <a href="#fld-packed_ldlt.uplo">uplo</a> : uplo,
    <a href="#fld-packed_ldlt.n">n</a> : int,
    <a href="#fld-packed_ldlt.data">data</a> : 'a Tensor.t,
    <a href="#fld-packed_ldlt.ipiv">ipiv</a> : Tensor.i64
  }
  type 'a <a href="#type-expert_solve_result">expert_solve_result</a> = {
    <a href="#fld-expert_solve_result.solution">solution</a> : 'a Tensor.t,
    <a href="#fld-expert_solve_result.rcond">rcond</a> : real,
    <a href="#fld-expert_solve_result.ferr">ferr</a> : Tensor.f64,
    <a href="#fld-expert_solve_result.berr">berr</a> : Tensor.f64,
    <a href="#fld-expert_solve_result.equilibrated">equilibrated</a> : bool
  }
  datatype <a href="#type-orth_method">orth_method</a> =
      <a href="#con-orthmgsreorth">OrthMgsReorth</a>
    | <a href="#con-orthhouseholder">OrthHouseholder</a>
  val <a href="#val-pbtrf">pbtrf</a> : 'a Blas.sym_banded -&gt; 'a Blas.sym_banded
  val <a href="#val-pbtrs">pbtrs</a> : 'a Blas.sym_banded * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-bandedslogdet">bandedSlogdet</a> : 'a Blas.banded -&gt; {<a href="#fld-bandedslogdet.sign">sign</a> : 'a, <a href="#fld-bandedslogdet.logabsdet">logabsdet</a> : real}
  val <a href="#val-bandedspdslogdet">bandedSpdSlogdet</a> : 'a Blas.sym_banded -&gt; real
  val <a href="#val-pptrf">pptrf</a> : 'a Blas.packed -&gt; 'a Blas.packed
  val <a href="#val-pptrs">pptrs</a> : 'a Blas.packed * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-sptrf">sptrf</a> : 'a Blas.packed -&gt; 'a packed_ldlt
  val <a href="#val-sptrs">sptrs</a> : 'a packed_ldlt * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-hptrf">hptrf</a> : 'a Blas.packed -&gt; 'a packed_ldlt
  val <a href="#val-hptrs">hptrs</a> : 'a packed_ldlt * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-geequ">geequ</a> : 'a Tensor.t -&gt; {<a href="#fld-geequ.r">r</a> : Tensor.f64, <a href="#fld-geequ.c">c</a> : Tensor.f64, <a href="#fld-geequ.rowcnd">rowcnd</a> : real, <a href="#fld-geequ.colcnd">colcnd</a> : real, <a href="#fld-geequ.amax">amax</a> : real}
  val <a href="#val-poequ">poequ</a> : 'a Tensor.t -&gt; {<a href="#fld-poequ.s">s</a> : Tensor.f64, <a href="#fld-poequ.scond">scond</a> : real, <a href="#fld-poequ.amax">amax</a> : real}
  val <a href="#val-gecon">gecon</a> : {<a href="#fld-gecon.norm">norm</a> : matrix_norm} -&gt; 'a Tensor.t -&gt; real
  val <a href="#val-pocon">pocon</a> : {<a href="#fld-pocon.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; real
  val <a href="#val-gesvx">gesvx</a> : {<a href="#fld-gesvx.equilibrate">equilibrate</a> : bool} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-posvx">posvx</a> : {<a href="#fld-posvx.uplo">uplo</a> : uplo, <a href="#fld-posvx.equilibrate">equilibrate</a> : bool} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-sysvx">sysvx</a> : {<a href="#fld-sysvx.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-solvetoeplitz">solveToeplitz</a> : {<a href="#fld-solvetoeplitz.firstcol">firstCol</a> : 'a Tensor.t, <a href="#fld-solvetoeplitz.firstrow">firstRow</a> : 'a Tensor.t option, <a href="#fld-solvetoeplitz.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-invtoeplitz">invToeplitz</a> : {<a href="#fld-invtoeplitz.firstcol">firstCol</a> : 'a Tensor.t, <a href="#fld-invtoeplitz.firstrow">firstRow</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-orth">orth</a> : {<a href="#fld-orth.method">method</a> : orth_method, <a href="#fld-orth.tol">tol</a> : real option} -&gt; 'a Tensor.t -&gt; {q : 'a Tensor.t, rank : int}
  val <a href="#val-cholupdate">cholUpdate</a> : {<a href="#fld-cholupdate.uplo">uplo</a> : uplo} -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-choldowndate">cholDowndate</a> : {<a href="#fld-choldowndate.uplo">uplo</a> : uplo} -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-qrupdate">qrUpdate</a> : {<a href="#fld-qrupdate.q">q</a> : Tensor.f64, <a href="#fld-qrupdate.r">r</a> : Tensor.f64, <a href="#fld-qrupdate.u">u</a> : Tensor.f64, <a href="#fld-qrupdate.v">v</a> : Tensor.f64} -&gt; {q : Tensor.f64, r : Tensor.f64}
  val <a href="#val-qrinsertcol">qrInsertCol</a> : {<a href="#fld-qrinsertcol.q">q</a> : Tensor.f64, <a href="#fld-qrinsertcol.r">r</a> : Tensor.f64, <a href="#fld-qrinsertcol.col">col</a> : int, <a href="#fld-qrinsertcol.v">v</a> : Tensor.f64} -&gt; {q : Tensor.f64, r : Tensor.f64}
  val <a href="#val-qrdeletecol">qrDeleteCol</a> : {<a href="#fld-qrdeletecol.q">q</a> : Tensor.f64, <a href="#fld-qrdeletecol.r">r</a> : Tensor.f64, <a href="#fld-qrdeletecol.col">col</a> : int} -&gt; {q : Tensor.f64, r : Tensor.f64}
  datatype <a href="#type-eig_range">eig_range</a> =
      <a href="#con-eigall">EigAll</a>
    | <a href="#con-eigvalue">EigValue</a> of {<a href="#fld-eigvalue.vl">vl</a> : real, <a href="#fld-eigvalue.vu">vu</a> : real}
    | <a href="#con-eigindex">EigIndex</a> of {<a href="#fld-eigindex.il">il</a> : int, <a href="#fld-eigindex.iu">iu</a> : int}
  val <a href="#val-gqr">gqr</a> : 'a Tensor.t * 'a Tensor.t -&gt; {<a href="#fld-gqr.q">q</a> : 'a Tensor.t, <a href="#fld-gqr.r">r</a> : 'a Tensor.t, <a href="#fld-gqr.z">z</a> : 'a Tensor.t, <a href="#fld-gqr.t">t</a> : 'a Tensor.t}
  val <a href="#val-grq">grq</a> : 'a Tensor.t * 'a Tensor.t -&gt; {<a href="#fld-grq.r">r</a> : 'a Tensor.t, <a href="#fld-grq.q">q</a> : 'a Tensor.t, <a href="#fld-grq.z">z</a> : 'a Tensor.t, <a href="#fld-grq.t">t</a> : 'a Tensor.t}
  val <a href="#val-gglse">gglse</a> : {<a href="#fld-gglse.a">a</a> : 'a Tensor.t, <a href="#fld-gglse.b">b</a> : 'a Tensor.t, <a href="#fld-gglse.c">c</a> : 'a Tensor.t, <a href="#fld-gglse.d">d</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-ggglm">ggglm</a> : {<a href="#fld-ggglm.a">a</a> : 'a Tensor.t, <a href="#fld-ggglm.b">b</a> : 'a Tensor.t, <a href="#fld-ggglm.d">d</a> : 'a Tensor.t} -&gt; {x : 'a Tensor.t, y : 'a Tensor.t}
  val <a href="#val-ggsvd3">ggsvd3</a> : Tensor.f64 * Tensor.f64 -&gt; {
    <a href="#fld-ggsvd3.u">u</a> : Tensor.f64, <a href="#fld-ggsvd3.v">v</a> : Tensor.f64, <a href="#fld-ggsvd3.q">q</a> : Tensor.f64,
    <a href="#fld-ggsvd3.c">c</a> : Tensor.f64, <a href="#fld-ggsvd3.s">s</a> : Tensor.f64, <a href="#fld-ggsvd3.r">r</a> : Tensor.f64,
    <a href="#fld-ggsvd3.k">k</a> : int, <a href="#fld-ggsvd3.l">l</a> : int
  }
  val <a href="#val-sbev">sbev</a> : 'a Blas.sym_banded -&gt; {<a href="#fld-sbev.values">values</a> : Tensor.f64, <a href="#fld-sbev.vectors">vectors</a> : 'a Tensor.t}
  val <a href="#val-stevr">stevr</a> : {<a href="#fld-stevr.range">range</a> : eig_range, <a href="#fld-stevr.abstol">abstol</a> : real option} -&gt; {diag : Tensor.f64, offDiag : Tensor.f64} -&gt; {
    values : Tensor.f64,
    vectors : Tensor.f64
  }
  val <a href="#val-syevr">syevr</a> : {<a href="#fld-syevr.uplo">uplo</a> : uplo, <a href="#fld-syevr.range">range</a> : eig_range, <a href="#fld-syevr.abstol">abstol</a> : real option} -&gt; 'a Tensor.t -&gt; {
    values : Tensor.f64,
    vectors : 'a Tensor.t
  }
  val <a href="#val-syevx">syevx</a> : {<a href="#fld-syevx.uplo">uplo</a> : uplo, <a href="#fld-syevx.range">range</a> : eig_range, <a href="#fld-syevx.abstol">abstol</a> : real option} -&gt; 'a Tensor.t -&gt; {
    values : Tensor.f64,
    vectors : 'a Tensor.t
  }
  val <a href="#val-trsenreal">trsenReal</a> : {<a href="#fld-trsenreal.t">t</a> : Tensor.f64, <a href="#fld-trsenreal.z">z</a> : Tensor.f64, <a href="#fld-trsenreal.select">select</a> : TensorDtype.complex128 -&gt; bool} -&gt; {
    t : Tensor.f64, z : Tensor.f64, values : Tensor.c128,
    m : int, s : real, sep : real
  }
  val <a href="#val-trsencomplex">trsenComplex</a> : {<a href="#fld-trsencomplex.t">t</a> : Tensor.c128, <a href="#fld-trsencomplex.z">z</a> : Tensor.c128, <a href="#fld-trsencomplex.select">select</a> : TensorDtype.complex128 -&gt; bool} -&gt; {
    t : Tensor.c128, z : Tensor.c128, values : Tensor.c128,
    m : int, s : real, sep : real
  }
  val <a href="#val-tgsenreal">tgsenReal</a> : {<a href="#fld-tgsenreal.aa">aa</a> : Tensor.f64, <a href="#fld-tgsenreal.bb">bb</a> : Tensor.f64, <a href="#fld-tgsenreal.q">q</a> : Tensor.f64, <a href="#fld-tgsenreal.z">z</a> : Tensor.f64,
                   <a href="#fld-tgsenreal.select">select</a> : TensorDtype.complex128 * real -&gt; bool} -&gt; {
    aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
    alpha : Tensor.c128, beta : Tensor.f64, m : int, pl : real, pr : real
  }
  val <a href="#val-tgsencomplex">tgsenComplex</a> : {<a href="#fld-tgsencomplex.aa">aa</a> : Tensor.c128, <a href="#fld-tgsencomplex.bb">bb</a> : Tensor.c128, <a href="#fld-tgsencomplex.q">q</a> : Tensor.c128, <a href="#fld-tgsencomplex.z">z</a> : Tensor.c128,
                      <a href="#fld-tgsencomplex.select">select</a> : TensorDtype.complex128 * TensorDtype.complex128 -&gt; bool} -&gt; {
    aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
    alpha : Tensor.c128, beta : Tensor.c128, m : int, pl : real, pr : real
  }
  val <a href="#val-eigboth">eigBoth</a> : Tensor.f64 -&gt; {
    <a href="#fld-eigboth.values">values</a> : Tensor.c128,
    <a href="#fld-eigboth.leftvectors">leftVectors</a> : Tensor.c128,
    <a href="#fld-eigboth.rightvectors">rightVectors</a> : Tensor.c128
  }
  val <a href="#val-eigbothcomplex">eigBothComplex</a> : Tensor.c128 -&gt; {
    <a href="#fld-eigbothcomplex.values">values</a> : Tensor.c128,
    <a href="#fld-eigbothcomplex.leftvectors">leftVectors</a> : Tensor.c128,
    <a href="#fld-eigbothcomplex.rightvectors">rightVectors</a> : Tensor.c128
  }
  val <a href="#val-trsnareal">trsnaReal</a> : {<a href="#fld-trsnareal.t">t</a> : Tensor.f64, <a href="#fld-trsnareal.z">z</a> : Tensor.f64} -&gt; {s : Tensor.f64, sep : Tensor.f64}
  val <a href="#val-trsnacomplex">trsnaComplex</a> : {<a href="#fld-trsnacomplex.t">t</a> : Tensor.c128, <a href="#fld-trsnacomplex.z">z</a> : Tensor.c128} -&gt; {s : Tensor.f64, sep : Tensor.f64}
  val <a href="#val-qep">qep</a> : {<a href="#fld-qep.m">m</a> : Tensor.f64, <a href="#fld-qep.c">c</a> : Tensor.f64, <a href="#fld-qep.k">k</a> : Tensor.f64} -&gt; {
    alpha : Tensor.c128, beta : Tensor.f64,
    rightVectors : Tensor.c128, leftVectors : Tensor.c128,
    backwardErrors : Tensor.f64
  }
  val <a href="#val-pep">pep</a> : Tensor.f64 list -&gt; {
    <a href="#fld-pep.alpha">alpha</a> : Tensor.c128, <a href="#fld-pep.beta">beta</a> : Tensor.f64,
    <a href="#fld-pep.rightvectors">rightVectors</a> : Tensor.c128, <a href="#fld-pep.backwarderrors">backwardErrors</a> : Tensor.f64
  }
  val <a href="#val-sinm">sinm</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-cosm">cosm</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-sincosm">sinCosm</a> : 'a Tensor.t -&gt; {<a href="#fld-sincosm.sin">sin</a> : 'a Tensor.t, <a href="#fld-sincosm.cos">cos</a> : 'a Tensor.t}
  val <a href="#val-sinhm">sinhm</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-coshm">coshm</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-sinhcoshm">sinhCoshm</a> : 'a Tensor.t -&gt; {<a href="#fld-sinhcoshm.sinh">sinh</a> : 'a Tensor.t, <a href="#fld-sinhcoshm.cosh">cosh</a> : 'a Tensor.t}
  val <a href="#val-matrixrealpower">matrixRealPower</a> : Tensor.c128 * real -&gt; Tensor.c128
  val <a href="#val-matrixrealpowerreal">matrixRealPowerReal</a> : Tensor.f64 * real -&gt; Tensor.c128
  val <a href="#val-funm">funm</a> : {<a href="#fld-funm.f">f</a> : TensorDtype.complex128 -&gt; TensorDtype.complex128,
              <a href="#fld-funm.deriv">deriv</a> : (int * TensorDtype.complex128 -&gt; TensorDtype.complex128) option} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-funmreal">funmReal</a> : {<a href="#fld-funmreal.f">f</a> : TensorDtype.complex128 -&gt; TensorDtype.complex128,
                  <a href="#fld-funmreal.deriv">deriv</a> : (int * TensorDtype.complex128 -&gt; TensorDtype.complex128) option} -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-expmfrechet">expmFrechet</a> : Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-expmfrechet.value">value</a> : Tensor.f64, <a href="#fld-expmfrechet.frechet">frechet</a> : Tensor.f64}
  val <a href="#val-expmfrechetcomplex">expmFrechetComplex</a> : Tensor.c128 * Tensor.c128 -&gt; {<a href="#fld-expmfrechetcomplex.value">value</a> : Tensor.c128, <a href="#fld-expmfrechetcomplex.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-logmfrechet">logmFrechet</a> : Tensor.c128 * Tensor.c128 -&gt; {<a href="#fld-logmfrechet.value">value</a> : Tensor.c128, <a href="#fld-logmfrechet.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-logmfrechetreal">logmFrechetReal</a> : Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-logmfrechetreal.value">value</a> : Tensor.c128, <a href="#fld-logmfrechetreal.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-sqrtmfrechet">sqrtmFrechet</a> : Tensor.c128 * Tensor.c128 -&gt; {<a href="#fld-sqrtmfrechet.value">value</a> : Tensor.c128, <a href="#fld-sqrtmfrechet.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-sqrtmfrechetreal">sqrtmFrechetReal</a> : Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-sqrtmfrechetreal.value">value</a> : Tensor.c128, <a href="#fld-sqrtmfrechetreal.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-expmcond">expmCond</a> : Tensor.f64 -&gt; real
  val <a href="#val-logmcond">logmCond</a> : Tensor.c128 -&gt; real
  val <a href="#val-sqrtmcond">sqrtmCond</a> : Tensor.c128 -&gt; real
  val <a href="#val-care">care</a> : {<a href="#fld-care.a">a</a> : Tensor.f64, <a href="#fld-care.b">b</a> : Tensor.f64, <a href="#fld-care.q">q</a> : Tensor.f64, <a href="#fld-care.r">r</a> : Tensor.f64, <a href="#fld-care.s">s</a> : Tensor.f64 option} -&gt; Tensor.f64
  val <a href="#val-dare">dare</a> : {<a href="#fld-dare.a">a</a> : Tensor.f64, <a href="#fld-dare.b">b</a> : Tensor.f64, <a href="#fld-dare.q">q</a> : Tensor.f64, <a href="#fld-dare.r">r</a> : Tensor.f64, <a href="#fld-dare.s">s</a> : Tensor.f64 option} -&gt; Tensor.f64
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

## Storage Format Conversions (\`F01\`/\`F07\`)

### <a name="type-pack_kind"></a>`pack_kind`

```sml
datatype pack_kind =
    PackTriangular
  | PackSymmetric
  | PackHermitian
```

Matrix symmetry interpretation when unpacking packed, banded, or RFP storage.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-packtriangular"></a>`PackTriangular` |  | Unpack as triangular matrix with zeros in the opposite triangle. |
| <a name="con-packsymmetric"></a>`PackSymmetric` |  | Unpack as symmetric matrix mirroring `A(i, j) = A(j, i)`. |
| <a name="con-packhermitian"></a>`PackHermitian` |  | Unpack as Hermitian matrix mirroring `A(i, j) = conj(A(j, i))`. |

### <a name="type-rfp"></a>`rfp`

```sml
type 'a rfp = {
  transr : Blas.trans,
  uplo : uplo,
  n : int,
  data : 'a Tensor.t
}
```

Rectangular Full Packed (RFP) matrix descriptor (`n x n` triangle stored compactly).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rfp.transr"></a>`transr` | `Blas.trans` |  |
| <a name="fld-rfp.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-rfp.n"></a>`n` | `int` |  |
| <a name="fld-rfp.data"></a>`data` | `'a Tensor.t` |  |

### <a name="val-fulltopacked"></a>`fullToPacked`

```sml
val fullToPacked : {uplo : uplo} -> 'a Tensor.t -> 'a Blas.packed
```

`fullToPacked {uplo} a` packs triangle `uplo` of square matrix `a` into 1-D packed storage.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fulltopacked.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-packedtofull"></a>`packedToFull`

```sml
val packedToFull : {kind : pack_kind} -> 'a Blas.packed -> 'a Tensor.t
```

`packedToFull {kind} ap` unpacks packed matrix `ap` into a full square matrix using symmetry `kind`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packedtofull.kind"></a>`kind` | `pack_kind` |  |

### <a name="val-fulltobanded"></a>`fullToBanded`

```sml
val fullToBanded : {kl : int, ku : int} -> 'a Tensor.t -> 'a Blas.banded
```

`fullToBanded {kl, ku} a` extracts `kl` subdiagonals and `ku` superdiagonals into banded storage.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fulltobanded.kl"></a>`kl` | `int` |  |
| <a name="fld-fulltobanded.ku"></a>`ku` | `int` |  |

### <a name="val-bandedtofull"></a>`bandedToFull`

```sml
val bandedToFull : 'a Blas.banded -> 'a Tensor.t
```

`bandedToFull ab` expands general banded matrix `ab` into a full 2-D matrix.

### <a name="val-fulltosymbanded"></a>`fullToSymBanded`

```sml
val fullToSymBanded : {uplo : uplo, k : int} -> 'a Tensor.t -> 'a Blas.sym_banded
```

`fullToSymBanded {uplo, k} a` extracts triangle `uplo` with bandwidth `k` into symmetric banded storage.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fulltosymbanded.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-fulltosymbanded.k"></a>`k` | `int` |  |

### <a name="val-symbandedtofull"></a>`symBandedToFull`

```sml
val symBandedToFull : {kind : pack_kind} -> 'a Blas.sym_banded -> 'a Tensor.t
```

`symBandedToFull {kind} ab` expands symmetric/Hermitian/triangular banded matrix `ab` to a full matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symbandedtofull.kind"></a>`kind` | `pack_kind` |  |

### <a name="val-fulltorfp"></a>`fullToRfp`

```sml
val fullToRfp : {transr : Blas.trans, uplo : uplo} -> 'a Tensor.t -> 'a rfp
```

`fullToRfp {transr, uplo} a` converts triangle `uplo` of square `a` into Rectangular Full Packed format.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fulltorfp.transr"></a>`transr` | `Blas.trans` |  |
| <a name="fld-fulltorfp.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-rfptofull"></a>`rfpToFull`

```sml
val rfpToFull : {kind : pack_kind} -> 'a rfp -> 'a Tensor.t
```

`rfpToFull {kind} rf` expands Rectangular Full Packed matrix `rf` into a full square matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rfptofull.kind"></a>`kind` | `pack_kind` |  |

## Banded/Packed Factorizations, Equilibration, Refinement, Toeplitz &amp; Updates (\`F03\`/\`F04\`/\`F05\`/\`F07\`)

### <a name="type-packed_ldlt"></a>`packed_ldlt`

```sml
type 'a packed_ldlt = {
  uplo : uplo,
  n : int,
  data : 'a Tensor.t,
  ipiv : Tensor.i64
}
```

Packed Bunch-Kaufman factorization record returned by [`sptrf`](#val-sptrf) and [`hptrf`](#val-hptrf).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packed_ldlt.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-packed_ldlt.n"></a>`n` | `int` |  |
| <a name="fld-packed_ldlt.data"></a>`data` | `'a Tensor.t` |  |
| <a name="fld-packed_ldlt.ipiv"></a>`ipiv` | `Tensor.i64` |  |

### <a name="type-expert_solve_result"></a>`expert_solve_result`

```sml
type 'a expert_solve_result = {
  solution : 'a Tensor.t,
  rcond : real,
  ferr : Tensor.f64,
  berr : Tensor.f64,
  equilibrated : bool
}
```

Expert linear solver output carrying refined solution, condition estimate, and Skeel error bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-expert_solve_result.solution"></a>`solution` | `'a Tensor.t` |  |
| <a name="fld-expert_solve_result.rcond"></a>`rcond` | `real` |  |
| <a name="fld-expert_solve_result.ferr"></a>`ferr` | `Tensor.f64` |  |
| <a name="fld-expert_solve_result.berr"></a>`berr` | `Tensor.f64` |  |
| <a name="fld-expert_solve_result.equilibrated"></a>`equilibrated` | `bool` |  |

### <a name="type-orth_method"></a>`orth_method`

```sml
datatype orth_method =
    OrthMgsReorth
  | OrthHouseholder
```

Orthogonalization algorithm selector for [`orth`](#val-orth) (`F05`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-orthmgsreorth"></a>`OrthMgsReorth` |  | Column-pivoted Modified Gram-Schmidt with Kahan-Parlett reorthogonalization. |
| <a name="con-orthhouseholder"></a>`OrthHouseholder` |  | Column-pivoted Householder QR orthogonalization. |

### <a name="val-pbtrf"></a>`pbtrf`

```sml
val pbtrf : 'a Blas.sym_banded -> 'a Blas.sym_banded
```

`pbtrf ab` computes the banded Cholesky factor of SPD/HPD banded matrix `ab`.

### <a name="val-pbtrs"></a>`pbtrs`

```sml
val pbtrs : 'a Blas.sym_banded * 'a Tensor.t -> 'a Tensor.t
```

`pbtrs (fac, rhs)` solves `A @ X = B` given banded Cholesky factor `fac`.

### <a name="val-bandedslogdet"></a>`bandedSlogdet`

```sml
val bandedSlogdet : 'a Blas.banded -> {sign : 'a, logabsdet : real}
```

`bandedSlogdet ab` computes overflow-safe `{sign, logabsdet}` of square general banded matrix `ab`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bandedslogdet.sign"></a>`sign` | `'a` |  |
| <a name="fld-bandedslogdet.logabsdet"></a>`logabsdet` | `real` |  |

### <a name="val-bandedspdslogdet"></a>`bandedSpdSlogdet`

```sml
val bandedSpdSlogdet : 'a Blas.sym_banded -> real
```

`bandedSpdSlogdet ab` computes `ln(det(A))` of SPD/HPD banded matrix `ab` via [`pbtrf`](#val-pbtrf).

### <a name="val-pptrf"></a>`pptrf`

```sml
val pptrf : 'a Blas.packed -> 'a Blas.packed
```

`pptrf ap` computes the packed Cholesky factor of SPD/HPD packed matrix `ap`.

### <a name="val-pptrs"></a>`pptrs`

```sml
val pptrs : 'a Blas.packed * 'a Tensor.t -> 'a Tensor.t
```

`pptrs (fac, rhs)` solves `A @ X = B` given packed Cholesky factor `fac`.

### <a name="val-sptrf"></a>`sptrf`

```sml
val sptrf : 'a Blas.packed -> 'a packed_ldlt
```

`sptrf ap` computes the packed symmetric Bunch-Kaufman factorization of `ap`.

### <a name="val-sptrs"></a>`sptrs`

```sml
val sptrs : 'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t
```

`sptrs (fac, rhs)` solves symmetric system `A @ X = B` given [`sptrf`](#val-sptrf) factor `fac`.

### <a name="val-hptrf"></a>`hptrf`

```sml
val hptrf : 'a Blas.packed -> 'a packed_ldlt
```

`hptrf ap` computes the packed Hermitian Bunch-Kaufman factorization of `ap`.

### <a name="val-hptrs"></a>`hptrs`

```sml
val hptrs : 'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t
```

`hptrs (fac, rhs)` solves Hermitian system `A @ X = B` given [`hptrf`](#val-hptrf) factor `fac`.

### <a name="val-geequ"></a>`geequ`

```sml
val geequ : 'a Tensor.t -> {r : Tensor.f64, c : Tensor.f64, rowcnd : real, colcnd : real, amax : real}
```

`geequ a` computes row and column equilibration scale factors for general matrix `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-geequ.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-geequ.c"></a>`c` | `Tensor.f64` |  |
| <a name="fld-geequ.rowcnd"></a>`rowcnd` | `real` |  |
| <a name="fld-geequ.colcnd"></a>`colcnd` | `real` |  |
| <a name="fld-geequ.amax"></a>`amax` | `real` |  |

### <a name="val-poequ"></a>`poequ`

```sml
val poequ : 'a Tensor.t -> {s : Tensor.f64, scond : real, amax : real}
```

`poequ a` computes symmetric diagonal equilibration scale factors for SPD/HPD matrix `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-poequ.s"></a>`s` | `Tensor.f64` |  |
| <a name="fld-poequ.scond"></a>`scond` | `real` |  |
| <a name="fld-poequ.amax"></a>`amax` | `real` |  |

### <a name="val-gecon"></a>`gecon`

```sml
val gecon : {norm : matrix_norm} -> 'a Tensor.t -> real
```

`gecon {norm} a` estimates the reciprocal 1-norm or inf-norm condition number via Hager-Higham.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gecon.norm"></a>`norm` | `matrix_norm` |  |

### <a name="val-pocon"></a>`pocon`

```sml
val pocon : {uplo : uplo} -> 'a Tensor.t -> real
```

`pocon {uplo} a` estimates the reciprocal 1-norm condition number of SPD/HPD `a` via Cholesky.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pocon.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-gesvx"></a>`gesvx`

```sml
val gesvx : {equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`gesvx {equilibrate} (a, b)` solves `A @ X = B` with optional equilibration, [`DotAcc`](../../math/float/str/DotAcc.md) refinement, and error bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gesvx.equilibrate"></a>`equilibrate` | `bool` |  |

### <a name="val-posvx"></a>`posvx`

```sml
val posvx : {uplo : uplo, equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`posvx {uplo, equilibrate} (a, b)` solves SPD/HPD `A @ X = B` with optional equilibration and [`DotAcc`](../../math/float/str/DotAcc.md) refinement.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-posvx.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-posvx.equilibrate"></a>`equilibrate` | `bool` |  |

### <a name="val-sysvx"></a>`sysvx`

```sml
val sysvx : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`sysvx {uplo} (a, b)` solves symmetric `A @ X = B` via Bunch-Kaufman with [`DotAcc`](../../math/float/str/DotAcc.md) iterative refinement.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sysvx.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-solvetoeplitz"></a>`solveToeplitz`

```sml
val solveToeplitz : {firstCol : 'a Tensor.t, firstRow : 'a Tensor.t option, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`solveToeplitz {firstCol, firstRow, rhs}` solves a symmetric or general Toeplitz system in O(n^2) via Levinson.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvetoeplitz.firstcol"></a>`firstCol` | `'a Tensor.t` |  |
| <a name="fld-solvetoeplitz.firstrow"></a>`firstRow` | `'a Tensor.t option` |  |
| <a name="fld-solvetoeplitz.rhs"></a>`rhs` | `'a Tensor.t` |  |

### <a name="val-invtoeplitz"></a>`invToeplitz`

```sml
val invToeplitz : {firstCol : 'a Tensor.t, firstRow : 'a Tensor.t option} -> 'a Tensor.t
```

`invToeplitz {firstCol, firstRow}` computes the explicit inverse of a Toeplitz matrix in O(n^2) via Trench.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-invtoeplitz.firstcol"></a>`firstCol` | `'a Tensor.t` |  |
| <a name="fld-invtoeplitz.firstrow"></a>`firstRow` | `'a Tensor.t option` |  |

### <a name="val-orth"></a>`orth`

```sml
val orth : {method : orth_method, tol : real option} -> 'a Tensor.t -> {q : 'a Tensor.t, rank : int}
```

`orth {method, tol} a` computes an orthonormal column basis `{q, rank}` for the range of `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-orth.method"></a>`method` | `orth_method` |  |
| <a name="fld-orth.tol"></a>`tol` | `real option` |  |

### <a name="val-cholupdate"></a>`cholUpdate`

```sml
val cholUpdate : {uplo : uplo} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`cholUpdate {uplo} (fac, x)` computes the Cholesky factor of `A + x @ x^T` in O(n^2) via Givens rotations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cholupdate.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-choldowndate"></a>`cholDowndate`

```sml
val cholDowndate : {uplo : uplo} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`cholDowndate {uplo} (fac, x)` computes the Cholesky factor of `A - x @ x^T` in O(n^2) via orthogonal `dchdd`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-choldowndate.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-qrupdate"></a>`qrUpdate`

```sml
val qrUpdate : {q : Tensor.f64, r : Tensor.f64, u : Tensor.f64, v : Tensor.f64} -> {q : Tensor.f64, r : Tensor.f64}
```

`qrUpdate {q, r, u, v}` updates QR factorization `Q @ R` to `Q @ R + u @ v^T` in O(mn) via DGKS.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qrupdate.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-qrupdate.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-qrupdate.u"></a>`u` | `Tensor.f64` |  |
| <a name="fld-qrupdate.v"></a>`v` | `Tensor.f64` |  |

### <a name="val-qrinsertcol"></a>`qrInsertCol`

```sml
val qrInsertCol : {q : Tensor.f64, r : Tensor.f64, col : int, v : Tensor.f64} -> {q : Tensor.f64, r : Tensor.f64}
```

`qrInsertCol {q, r, col, v}` inserts column `v` at index `col` into QR factorization `(q, r)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qrinsertcol.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-qrinsertcol.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-qrinsertcol.col"></a>`col` | `int` |  |
| <a name="fld-qrinsertcol.v"></a>`v` | `Tensor.f64` |  |

### <a name="val-qrdeletecol"></a>`qrDeleteCol`

```sml
val qrDeleteCol : {q : Tensor.f64, r : Tensor.f64, col : int} -> {q : Tensor.f64, r : Tensor.f64}
```

`qrDeleteCol {q, r, col}` removes column `col` from QR factorization `(q, r)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qrdeletecol.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-qrdeletecol.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-qrdeletecol.col"></a>`col` | `int` |  |

## Advanced Least Squares, GSVD, Subset/Banded EVD, Ordered Schur/QZ &amp; QEP/PEP (\`F02\`/\`F08\`)

### <a name="type-eig_range"></a>`eig_range`

```sml
datatype eig_range =
    EigAll
  | EigValue of {vl : real, vu : real}
  | EigIndex of {il : int, iu : int}
```

Eigenvalue subset selector for [`stevr`](#val-stevr), [`syevr`](#val-syevr), and [`syevx`](#val-syevx).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-eigall"></a>`EigAll` |  | Compute all eigenvalues and eigenvectors. |
| <a name="con-eigvalue"></a>`EigValue` | `{vl : real, vu : real}` | Compute eigenpairs with eigenvalues in half-open `(vl, vu]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eigvalue.vl"></a>`vl` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eigvalue.vu"></a>`vu` | `real` |  |
| <a name="con-eigindex"></a>`EigIndex` | `{il : int, iu : int}` | Compute eigenpairs with 0-based ascending indices `il <= i <= iu`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eigindex.il"></a>`il` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-eigindex.iu"></a>`iu` | `int` |  |

### <a name="val-gqr"></a>`gqr`

```sml
val gqr : 'a Tensor.t * 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t}
```

`gqr (a, b)` computes generalized QR factorization `A = Q @ R` and `B = Q @ T @ Z`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gqr.q"></a>`q` | `'a Tensor.t` |  |
| <a name="fld-gqr.r"></a>`r` | `'a Tensor.t` |  |
| <a name="fld-gqr.z"></a>`z` | `'a Tensor.t` |  |
| <a name="fld-gqr.t"></a>`t` | `'a Tensor.t` |  |

### <a name="val-grq"></a>`grq`

```sml
val grq : 'a Tensor.t * 'a Tensor.t -> {r : 'a Tensor.t, q : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t}
```

`grq (a, b)` computes generalized RQ factorization `A = R @ Q` and `B = Z @ T @ Q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grq.r"></a>`r` | `'a Tensor.t` |  |
| <a name="fld-grq.q"></a>`q` | `'a Tensor.t` |  |
| <a name="fld-grq.z"></a>`z` | `'a Tensor.t` |  |
| <a name="fld-grq.t"></a>`t` | `'a Tensor.t` |  |

### <a name="val-gglse"></a>`gglse`

```sml
val gglse : {a : 'a Tensor.t, b : 'a Tensor.t, c : 'a Tensor.t, d : 'a Tensor.t} -> 'a Tensor.t
```

`gglse {a, b, c, d}` solves equality-constrained least squares `min ||A x - c||_2` subject to `B x = d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gglse.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-gglse.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-gglse.c"></a>`c` | `'a Tensor.t` |  |
| <a name="fld-gglse.d"></a>`d` | `'a Tensor.t` |  |

### <a name="val-ggglm"></a>`ggglm`

```sml
val ggglm : {a : 'a Tensor.t, b : 'a Tensor.t, d : 'a Tensor.t} -> {x : 'a Tensor.t, y : 'a Tensor.t}
```

`ggglm {a, b, d}` solves general Gauss-Markov linear model `min ||y||_2` subject to `d = A x + B y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ggglm.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-ggglm.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-ggglm.d"></a>`d` | `'a Tensor.t` |  |

### <a name="val-ggsvd3"></a>`ggsvd3`

```sml
val ggsvd3 : Tensor.f64 * Tensor.f64 -> {
  u : Tensor.f64, v : Tensor.f64, q : Tensor.f64,
  c : Tensor.f64, s : Tensor.f64, r : Tensor.f64,
  k : int, l : int
}
```

`ggsvd3 (a, b)` computes generalized SVD `A = U D1 [0, R] Q^T`, `B = V D2 [0, R] Q^T`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ggsvd3.u"></a>`u` | `Tensor.f64` |  |
| <a name="fld-ggsvd3.v"></a>`v` | `Tensor.f64` |  |
| <a name="fld-ggsvd3.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-ggsvd3.c"></a>`c` | `Tensor.f64` |  |
| <a name="fld-ggsvd3.s"></a>`s` | `Tensor.f64` |  |
| <a name="fld-ggsvd3.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-ggsvd3.k"></a>`k` | `int` |  |
| <a name="fld-ggsvd3.l"></a>`l` | `int` |  |

### <a name="val-sbev"></a>`sbev`

```sml
val sbev : 'a Blas.sym_banded -> {values : Tensor.f64, vectors : 'a Tensor.t}
```

`sbev ab` computes ascending eigenvalues and eigenvectors of symmetric/Hermitian banded matrix `ab`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sbev.values"></a>`values` | `Tensor.f64` |  |
| <a name="fld-sbev.vectors"></a>`vectors` | `'a Tensor.t` |  |

### <a name="val-stevr"></a>`stevr`

```sml
val stevr : {range : eig_range, abstol : real option} -> {diag : Tensor.f64, offDiag : Tensor.f64} -> {
  values : Tensor.f64,
  vectors : Tensor.f64
}
```

`stevr {range, abstol} {diag, offDiag}` computes selected eigenpairs of a symmetric tridiagonal matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stevr.range"></a>`range` | `eig_range` |  |
| <a name="fld-stevr.abstol"></a>`abstol` | `real option` |  |

### <a name="val-syevr"></a>`syevr`

```sml
val syevr : {uplo : uplo, range : eig_range, abstol : real option} -> 'a Tensor.t -> {
  values : Tensor.f64,
  vectors : 'a Tensor.t
}
```

`syevr {uplo, range, abstol} a` computes selected eigenpairs of symmetric/Hermitian matrix `a` via MRRR.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-syevr.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-syevr.range"></a>`range` | `eig_range` |  |
| <a name="fld-syevr.abstol"></a>`abstol` | `real option` |  |

### <a name="val-syevx"></a>`syevx`

```sml
val syevx : {uplo : uplo, range : eig_range, abstol : real option} -> 'a Tensor.t -> {
  values : Tensor.f64,
  vectors : 'a Tensor.t
}
```

`syevx {uplo, range, abstol} a` computes selected eigenpairs of symmetric/Hermitian matrix `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-syevx.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-syevx.range"></a>`range` | `eig_range` |  |
| <a name="fld-syevx.abstol"></a>`abstol` | `real option` |  |

### <a name="val-trsenreal"></a>`trsenReal`

```sml
val trsenReal : {t : Tensor.f64, z : Tensor.f64, select : TensorDtype.complex128 -> bool} -> {
  t : Tensor.f64, z : Tensor.f64, values : Tensor.c128,
  m : int, s : real, sep : real
}
```

`trsenReal {t, z, select}` reorders real Schur form `(t, z)` moving selected eigenvalues to the top-left `m x m` block.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trsenreal.t"></a>`t` | `Tensor.f64` |  |
| <a name="fld-trsenreal.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-trsenreal.select"></a>`select` | `TensorDtype.complex128 -> bool` |  |

### <a name="val-trsencomplex"></a>`trsenComplex`

```sml
val trsenComplex : {t : Tensor.c128, z : Tensor.c128, select : TensorDtype.complex128 -> bool} -> {
  t : Tensor.c128, z : Tensor.c128, values : Tensor.c128,
  m : int, s : real, sep : real
}
```

`trsenComplex {t, z, select}` reorders complex Schur form `(t, z)` moving selected eigenvalues to the top-left.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trsencomplex.t"></a>`t` | `Tensor.c128` |  |
| <a name="fld-trsencomplex.z"></a>`z` | `Tensor.c128` |  |
| <a name="fld-trsencomplex.select"></a>`select` | `TensorDtype.complex128 -> bool` |  |

### <a name="val-tgsenreal"></a>`tgsenReal`

```sml
val tgsenReal : {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
                 select : TensorDtype.complex128 * real -> bool} -> {
  aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
  alpha : Tensor.c128, beta : Tensor.f64, m : int, pl : real, pr : real
}
```

`tgsenReal {aa, bb, q, z, select}` reorders real QZ decomposition moving selected pairs `(alpha, beta)` first.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tgsenreal.aa"></a>`aa` | `Tensor.f64` |  |
| <a name="fld-tgsenreal.bb"></a>`bb` | `Tensor.f64` |  |
| <a name="fld-tgsenreal.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-tgsenreal.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-tgsenreal.select"></a>`select` | `TensorDtype.complex128 * real -> bool` |  |

### <a name="val-tgsencomplex"></a>`tgsenComplex`

```sml
val tgsenComplex : {aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
                    select : TensorDtype.complex128 * TensorDtype.complex128 -> bool} -> {
  aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
  alpha : Tensor.c128, beta : Tensor.c128, m : int, pl : real, pr : real
}
```

`tgsenComplex {aa, bb, q, z, select}` reorders complex QZ decomposition moving selected pairs first.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tgsencomplex.aa"></a>`aa` | `Tensor.c128` |  |
| <a name="fld-tgsencomplex.bb"></a>`bb` | `Tensor.c128` |  |
| <a name="fld-tgsencomplex.q"></a>`q` | `Tensor.c128` |  |
| <a name="fld-tgsencomplex.z"></a>`z` | `Tensor.c128` |  |
| <a name="fld-tgsencomplex.select"></a>`select` | `TensorDtype.complex128 * TensorDtype.complex128 -> bool` |  |

### <a name="val-eigboth"></a>`eigBoth`

```sml
val eigBoth : Tensor.f64 -> {
  values : Tensor.c128,
  leftVectors : Tensor.c128,
  rightVectors : Tensor.c128
}
```

`eigBoth a` computes eigenvalues together with unit left and right eigenvectors of real matrix `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigboth.values"></a>`values` | `Tensor.c128` |  |
| <a name="fld-eigboth.leftvectors"></a>`leftVectors` | `Tensor.c128` |  |
| <a name="fld-eigboth.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |

### <a name="val-eigbothcomplex"></a>`eigBothComplex`

```sml
val eigBothComplex : Tensor.c128 -> {
  values : Tensor.c128,
  leftVectors : Tensor.c128,
  rightVectors : Tensor.c128
}
```

`eigBothComplex a` computes eigenvalues together with unit left and right eigenvectors of `c128` matrix `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigbothcomplex.values"></a>`values` | `Tensor.c128` |  |
| <a name="fld-eigbothcomplex.leftvectors"></a>`leftVectors` | `Tensor.c128` |  |
| <a name="fld-eigbothcomplex.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |

### <a name="val-trsnareal"></a>`trsnaReal`

```sml
val trsnaReal : {t : Tensor.f64, z : Tensor.f64} -> {s : Tensor.f64, sep : Tensor.f64}
```

`trsnaReal {t, z}` computes reciprocal eigenvalue condition numbers `s` and eigenvector separations `sep`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trsnareal.t"></a>`t` | `Tensor.f64` |  |
| <a name="fld-trsnareal.z"></a>`z` | `Tensor.f64` |  |

### <a name="val-trsnacomplex"></a>`trsnaComplex`

```sml
val trsnaComplex : {t : Tensor.c128, z : Tensor.c128} -> {s : Tensor.f64, sep : Tensor.f64}
```

`trsnaComplex {t, z}` computes reciprocal eigenvalue condition numbers `s` and separations `sep` for complex Schur.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trsnacomplex.t"></a>`t` | `Tensor.c128` |  |
| <a name="fld-trsnacomplex.z"></a>`z` | `Tensor.c128` |  |

### <a name="val-qep"></a>`qep`

```sml
val qep : {m : Tensor.f64, c : Tensor.f64, k : Tensor.f64} -> {
  alpha : Tensor.c128, beta : Tensor.f64,
  rightVectors : Tensor.c128, leftVectors : Tensor.c128,
  backwardErrors : Tensor.f64
}
```

`qep {m, c, k}` solves quadratic eigenvalue problem `(lambda^2 M + lambda C + K) x = 0` with tropical scaling.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qep.m"></a>`m` | `Tensor.f64` |  |
| <a name="fld-qep.c"></a>`c` | `Tensor.f64` |  |
| <a name="fld-qep.k"></a>`k` | `Tensor.f64` |  |

### <a name="val-pep"></a>`pep`

```sml
val pep : Tensor.f64 list -> {
  alpha : Tensor.c128, beta : Tensor.f64,
  rightVectors : Tensor.c128, backwardErrors : Tensor.f64
}
```

`pep coeffs` solves polynomial eigenvalue problem `(sum_j lambda^j A_j) x = 0` for `[A_0, ..., A_d]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pep.alpha"></a>`alpha` | `Tensor.c128` |  |
| <a name="fld-pep.beta"></a>`beta` | `Tensor.f64` |  |
| <a name="fld-pep.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |
| <a name="fld-pep.backwarderrors"></a>`backwardErrors` | `Tensor.f64` |  |

## Extended Matrix Functions, Frechet Derivatives &amp; Algebraic Riccati (\`F01\`)

### <a name="val-sinm"></a>`sinm`

```sml
val sinm : 'a Tensor.t -> 'a Tensor.t
```

`sinm a` computes the matrix sine `sin(A)` via Al-Mohy-Higham-Relton double-angle scaling.

### <a name="val-cosm"></a>`cosm`

```sml
val cosm : 'a Tensor.t -> 'a Tensor.t
```

`cosm a` computes the matrix cosine `cos(A)` via Al-Mohy-Higham-Relton double-angle scaling.

### <a name="val-sincosm"></a>`sinCosm`

```sml
val sinCosm : 'a Tensor.t -> {sin : 'a Tensor.t, cos : 'a Tensor.t}
```

`sinCosm a` simultaneously computes `{sin = sin(A), cos = cos(A)}` of square matrix `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sincosm.sin"></a>`sin` | `'a Tensor.t` |  |
| <a name="fld-sincosm.cos"></a>`cos` | `'a Tensor.t` |  |

### <a name="val-sinhm"></a>`sinhm`

```sml
val sinhm : 'a Tensor.t -> 'a Tensor.t
```

`sinhm a` computes the hyperbolic matrix sine `sinh(A)` via double-angle scaling.

### <a name="val-coshm"></a>`coshm`

```sml
val coshm : 'a Tensor.t -> 'a Tensor.t
```

`coshm a` computes the hyperbolic matrix cosine `cosh(A)` via double-angle scaling.

### <a name="val-sinhcoshm"></a>`sinhCoshm`

```sml
val sinhCoshm : 'a Tensor.t -> {sinh : 'a Tensor.t, cosh : 'a Tensor.t}
```

`sinhCoshm a` simultaneously computes `{sinh = sinh(A), cosh = cosh(A)}` of square matrix `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sinhcoshm.sinh"></a>`sinh` | `'a Tensor.t` |  |
| <a name="fld-sinhcoshm.cosh"></a>`cosh` | `'a Tensor.t` |  |

### <a name="val-matrixrealpower"></a>`matrixRealPower`

```sml
val matrixRealPower : Tensor.c128 * real -> Tensor.c128
```

`matrixRealPower (a, p)` computes the principal real matrix power `A^p` for complex `a` and real `p`.

### <a name="val-matrixrealpowerreal"></a>`matrixRealPowerReal`

```sml
val matrixRealPowerReal : Tensor.f64 * real -> Tensor.c128
```

`matrixRealPowerReal (a, p)` computes the principal real matrix power `A^p` for real `a` returning `c128`.

### <a name="val-funm"></a>`funm`

```sml
val funm : {f : TensorDtype.complex128 -> TensorDtype.complex128,
            deriv : (int * TensorDtype.complex128 -> TensorDtype.complex128) option} -> Tensor.c128 -> Tensor.c128
```

`funm {f, deriv} a` evaluates general analytic matrix function `f(A)` via Davies-Higham Schur-Parlett.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-funm.f"></a>`f` | `TensorDtype.complex128 -> TensorDtype.complex128` |  |
| <a name="fld-funm.deriv"></a>`deriv` | `(int * TensorDtype.complex128 -> TensorDtype.complex128) option` |  |

### <a name="val-funmreal"></a>`funmReal`

```sml
val funmReal : {f : TensorDtype.complex128 -> TensorDtype.complex128,
                deriv : (int * TensorDtype.complex128 -> TensorDtype.complex128) option} -> Tensor.f64 -> Tensor.c128
```

`funmReal {f, deriv} a` evaluates general analytic matrix function `f(A)` on real `a` returning `c128`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-funmreal.f"></a>`f` | `TensorDtype.complex128 -> TensorDtype.complex128` |  |
| <a name="fld-funmreal.deriv"></a>`deriv` | `(int * TensorDtype.complex128 -> TensorDtype.complex128) option` |  |

### <a name="val-expmfrechet"></a>`expmFrechet`

```sml
val expmFrechet : Tensor.f64 * Tensor.f64 -> {value : Tensor.f64, frechet : Tensor.f64}
```

`expmFrechet (a, e)` computes `expm(A)` and its Frechet derivative `L_exp(A, E)` via Al-Mohy-Higham.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-expmfrechet.value"></a>`value` | `Tensor.f64` |  |
| <a name="fld-expmfrechet.frechet"></a>`frechet` | `Tensor.f64` |  |

### <a name="val-expmfrechetcomplex"></a>`expmFrechetComplex`

```sml
val expmFrechetComplex : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`expmFrechetComplex (a, e)` computes complex `expm(A)` and Frechet derivative `L_exp(A, E)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-expmfrechetcomplex.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-expmfrechetcomplex.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-logmfrechet"></a>`logmFrechet`

```sml
val logmFrechet : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`logmFrechet (a, e)` computes `logm(A)` and its Frechet derivative `L_log(A, E)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logmfrechet.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-logmfrechet.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-logmfrechetreal"></a>`logmFrechetReal`

```sml
val logmFrechetReal : Tensor.f64 * Tensor.f64 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`logmFrechetReal (a, e)` computes `logm(A)` and `L_log(A, E)` for real matrices returning `c128`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logmfrechetreal.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-logmfrechetreal.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-sqrtmfrechet"></a>`sqrtmFrechet`

```sml
val sqrtmFrechet : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`sqrtmFrechet (a, e)` computes `sqrtm(A)` and its Frechet derivative `L_sqrt(A, E)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sqrtmfrechet.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-sqrtmfrechet.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-sqrtmfrechetreal"></a>`sqrtmFrechetReal`

```sml
val sqrtmFrechetReal : Tensor.f64 * Tensor.f64 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`sqrtmFrechetReal (a, e)` computes `sqrtm(A)` and `L_sqrt(A, E)` for real matrices returning `c128`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sqrtmfrechetreal.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-sqrtmfrechetreal.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-expmcond"></a>`expmCond`

```sml
val expmCond : Tensor.f64 -> real
```

`expmCond a` estimates the 1-norm relative condition number of `expm(A)` via Higham-Tisseur.

### <a name="val-logmcond"></a>`logmCond`

```sml
val logmCond : Tensor.c128 -> real
```

`logmCond a` estimates the 1-norm relative condition number of `logm(A)` via Higham-Tisseur.

### <a name="val-sqrtmcond"></a>`sqrtmCond`

```sml
val sqrtmCond : Tensor.c128 -> real
```

`sqrtmCond a` estimates the 1-norm relative condition number of `sqrtm(A)` via Higham-Tisseur.

### <a name="val-care"></a>`care`

```sml
val care : {a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, s : Tensor.f64 option} -> Tensor.f64
```

`care {a, b, q, r, s}` solves the continuous-time algebraic Riccati equation via Laub Schur + Newton-Kleinman.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-care.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-care.b"></a>`b` | `Tensor.f64` |  |
| <a name="fld-care.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-care.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-care.s"></a>`s` | `Tensor.f64 option` |  |

### <a name="val-dare"></a>`dare`

```sml
val dare : {a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, s : Tensor.f64 option} -> Tensor.f64
```

`dare {a, b, q, r, s}` solves the discrete-time algebraic Riccati equation via Laub QZ + Newton-Kleinman.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dare.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-dare.b"></a>`b` | `Tensor.f64` |  |
| <a name="fld-dare.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-dare.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-dare.s"></a>`s` | `Tensor.f64 option` |  |

---

<sub>Generated by runedoc from lib/tensor/lapack\_sig.sml; do not edit.</sub>
