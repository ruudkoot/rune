# signature SPARSE_EIGEN

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **SPARSE_EIGEN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 55 of 55 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_eigen\_sig.sml](../../../../lib/sparse/sparse_eigen_sig.sml) |

## Synopsis

```sml
signature SPARSE_EIGEN
structure SparseEigen :> SPARSE_EIGEN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseEigen`](../str/SparseEigen.md) | Sparse symmetric/Hermitian eigensolvers ([`eigsh`](#val-eigsh) Thick-Restart Lanczos and [`lobpcg`](#val-lobpcg)), general non-symmetric Krylov-Schur eigensolver ([`eigs`](#val-eigs)), and sparse SVD ([`svds`](#val-svds) Thick-Restart Golub-Kahan-Lanczos and [`svdsRandomized`](#val-svdsrandomized)). | [lib/sparse/sparse\_eigen.sml](../../../../lib/sparse/sparse_eigen.sml) |

Sparse symmetric/Hermitian eigensolvers ([`eigsh`](#val-eigsh) Thick-Restart Lanczos and
[`lobpcg`](#val-lobpcg)), general non-symmetric Krylov-Schur eigensolver ([`eigs`](#val-eigs)), FEAST
contour-integration eigensolvers ([`feastHermitian`](#val-feasthermitian), [`feastGeneral`](#val-feastgeneral),
[`feastGenHermitian`](#val-feastgenhermitian), [`feastGenGeneral`](#val-feastgengeneral)), sparse quadratic and polynomial
eigensolvers ([`sparseQep`](#val-sparseqep), [`sparsePep`](#val-sparsepep)), pure step-state reverse-communication
ARPACK and FEAST drivers, and sparse SVD ([`svds`](#val-svds), [`svdsRandomized`](#val-svdsrandomized)).

**Equivalents** NAG Mark 31.1 `F12` (`f12ac`, `f12ad`, `f12fc`, `f12j*`),
SciPy `scipy.sparse.linalg` ([`eigsh`](#val-eigsh), [`eigs`](#val-eigs), [`lobpcg`](#val-lobpcg), [`svds`](#val-svds)), `ARPACK-NG`,
`FEAST`, `PROPACK`, `SLEPc`, Julia `Arpack.jl` and `KrylovKit.jl`.

## Contents

[Symmetric / Hermitian Eigensolvers](#symmetric--hermitian-eigensolvers) &middot;
[General Non-Symmetric Eigensolvers](#general-non-symmetric-eigensolvers) &middot;
[Sparse SVD &amp; Basic Spectral Iterations](#sparse-svd--basic-spectral-iterations) &middot;
[FEAST Contour-Integration Subspace Eigensolver (\`F12\` \`f12j\*\`)](#feast-contour-integration-subspace-eigensolver-f12-f12j) &middot;
[Sparse Quadratic &amp; Polynomial Eigenproblems (\`F12\`)](#sparse-quadratic--polynomial-eigenproblems-f12) &middot;
[Pure Step-State Reverse-Communication ARPACK-Style Driver (\`f12ac\`/\`f12ad\`/\`f12fc\`)](#pure-step-state-reverse-communication-arpack-style-driver-f12acf12adf12fc)

## Interface

<pre>
signature SPARSE_EIGEN =
sig
  datatype <a href="#type-which_sym">which_sym</a> =
      <a href="#con-largestmag">LargestMag</a>
    | <a href="#con-smallestmag">SmallestMag</a>
    | <a href="#con-largestalg">LargestAlg</a>
    | <a href="#con-smallestalg">SmallestAlg</a>
    | <a href="#con-bothends">BothEnds</a>
  datatype <a href="#type-which_gen">which_gen</a> =
      <a href="#con-lm">LM</a>
    | <a href="#con-sm">SM</a>
    | <a href="#con-lr">LR</a>
    | <a href="#con-sr">SR</a>
    | <a href="#con-li">LI</a>
    | <a href="#con-si">SI</a>
  datatype <a href="#type-gen_mode">gen_mode</a> =
      <a href="#con-moderegular">ModeRegular</a>
    | <a href="#con-modeshiftinvert">ModeShiftInvert</a> of real
    | <a href="#con-modebuckling">ModeBuckling</a> of real
    | <a href="#con-modecayley">ModeCayley</a> of real
  type <a href="#type-eigsh_options">eigsh_options</a> = {
    <a href="#fld-eigsh_options.k">k</a> : int,
    <a href="#fld-eigsh_options.which">which</a> : which_sym,
    <a href="#fld-eigsh_options.tol">tol</a> : real,
    <a href="#fld-eigsh_options.maxiter">maxIter</a> : int,
    <a href="#fld-eigsh_options.ncv">ncv</a> : int option,
    <a href="#fld-eigsh_options.mode">mode</a> : gen_mode,
    <a href="#fld-eigsh_options.seed">seed</a> : Word64.word
  }
  type <a href="#type-lobpcg_options">lobpcg_options</a> = {
    <a href="#fld-lobpcg_options.k">k</a> : int,
    <a href="#fld-lobpcg_options.largest">largest</a> : bool,
    <a href="#fld-lobpcg_options.tol">tol</a> : real,
    <a href="#fld-lobpcg_options.maxiter">maxIter</a> : int,
    <a href="#fld-lobpcg_options.seed">seed</a> : Word64.word
  }
  type <a href="#type-eigs_options">eigs_options</a> = {
    <a href="#fld-eigs_options.k">k</a> : int,
    <a href="#fld-eigs_options.which">which</a> : which_gen,
    <a href="#fld-eigs_options.tol">tol</a> : real,
    <a href="#fld-eigs_options.maxiter">maxIter</a> : int,
    <a href="#fld-eigs_options.ncv">ncv</a> : int option,
    <a href="#fld-eigs_options.sigma">sigma</a> : TensorDtype.complex128 option,
    <a href="#fld-eigs_options.seed">seed</a> : Word64.word
  }
  datatype <a href="#type-svd_which">svd_which</a> =
      <a href="#con-svdlargest">SvdLargest</a>
    | <a href="#con-svdsmallest">SvdSmallest</a>
  type <a href="#type-svds_options">svds_options</a> = {
    <a href="#fld-svds_options.k">k</a> : int,
    <a href="#fld-svds_options.which">which</a> : svd_which,
    <a href="#fld-svds_options.tol">tol</a> : real,
    <a href="#fld-svds_options.maxiter">maxIter</a> : int,
    <a href="#fld-svds_options.ncv">ncv</a> : int option,
    <a href="#fld-svds_options.seed">seed</a> : Word64.word
  }
  type 'a <a href="#type-eigsh_result">eigsh_result</a> = {
    <a href="#fld-eigsh_result.values">values</a> : Tensor.f64,
    <a href="#fld-eigsh_result.vectors">vectors</a> : 'a Tensor.t,
    <a href="#fld-eigsh_result.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-eigsh_result.iterations">iterations</a> : int,
    <a href="#fld-eigsh_result.nconv">nconv</a> : int,
    <a href="#fld-eigsh_result.converged">converged</a> : bool
  }
  type 'a <a href="#type-eigs_result">eigs_result</a> = {
    <a href="#fld-eigs_result.values">values</a> : Tensor.c128,
    <a href="#fld-eigs_result.vectors">vectors</a> : Tensor.c128,
    <a href="#fld-eigs_result.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-eigs_result.iterations">iterations</a> : int,
    <a href="#fld-eigs_result.nconv">nconv</a> : int,
    <a href="#fld-eigs_result.converged">converged</a> : bool
  }
  type 'a <a href="#type-svds_result">svds_result</a> = {
    <a href="#fld-svds_result.u">u</a> : 'a Tensor.t,
    <a href="#fld-svds_result.s">s</a> : Tensor.f64,
    <a href="#fld-svds_result.vh">vh</a> : 'a Tensor.t,
    <a href="#fld-svds_result.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-svds_result.iterations">iterations</a> : int,
    <a href="#fld-svds_result.nconv">nconv</a> : int,
    <a href="#fld-svds_result.converged">converged</a> : bool
  }
  val <a href="#val-defaulteigshoptions">defaultEigshOptions</a> : eigsh_options
  val <a href="#val-defaultlobpcgoptions">defaultLobpcgOptions</a> : lobpcg_options
  val <a href="#val-defaulteigsoptions">defaultEigsOptions</a> : eigs_options
  val <a href="#val-defaultsvdsoptions">defaultSvdsOptions</a> : svds_options
  val <a href="#val-eigsh">eigsh</a> : eigsh_options -&gt; {<a href="#fld-eigsh.a">a</a> : 'a SparseMat.t, <a href="#fld-eigsh.b">b</a> : 'a SparseMat.t option} -&gt; 'a eigsh_result
  val <a href="#val-eigshop">eigshOp</a> : eigsh_options -&gt; {<a href="#fld-eigshop.a">a</a> : 'a LinearOp.t, <a href="#fld-eigshop.bop">bOp</a> : 'a LinearOp.t option} -&gt; 'a eigsh_result
  val <a href="#val-lobpcg">lobpcg</a> : lobpcg_options -&gt; {<a href="#fld-lobpcg.a">a</a> : 'a LinearOp.t, <a href="#fld-lobpcg.b">b</a> : 'a LinearOp.t option, <a href="#fld-lobpcg.precond">precond</a> : 'a LinearOp.t option, <a href="#fld-lobpcg.x0">x0</a> : 'a Tensor.t option} -&gt; 'a eigsh_result
  val <a href="#val-eigs">eigs</a> : eigs_options -&gt; {<a href="#fld-eigs.a">a</a> : 'a SparseMat.t, <a href="#fld-eigs.b">b</a> : 'a SparseMat.t option} -&gt; 'a eigs_result
  val <a href="#val-eigsop">eigsOp</a> : eigs_options -&gt; {<a href="#fld-eigsop.a">a</a> : 'a LinearOp.t} -&gt; 'a eigs_result
  val <a href="#val-svds">svds</a> : svds_options -&gt; 'a SparseMat.t -&gt; 'a svds_result
  val <a href="#val-svdsop">svdsOp</a> : svds_options -&gt; 'a LinearOp.t -&gt; 'a svds_result
  val <a href="#val-svdsrandomized">svdsRandomized</a> : {<a href="#fld-svdsrandomized.k">k</a> : int, <a href="#fld-svdsrandomized.oversampling">oversampling</a> : int, <a href="#fld-svdsrandomized.npoweriter">nPowerIter</a> : int, <a href="#fld-svdsrandomized.seed">seed</a> : Word64.word} -&gt; 'a SparseMat.t -&gt; {
    u : 'a Tensor.t,
    s : Tensor.f64,
    vh : 'a Tensor.t
  }
  val <a href="#val-poweriteration">powerIteration</a> : {<a href="#fld-poweriteration.tol">tol</a> : real, <a href="#fld-poweriteration.maxiter">maxIter</a> : int, <a href="#fld-poweriteration.seed">seed</a> : Word64.word} -&gt; 'a LinearOp.t -&gt; {
    value : real,
    vector : 'a Tensor.t,
    iterations : int,
    converged : bool
  }
  val <a href="#val-inverseiteration">inverseIteration</a> : {<a href="#fld-inverseiteration.shift">shift</a> : real, <a href="#fld-inverseiteration.tol">tol</a> : real, <a href="#fld-inverseiteration.maxiter">maxIter</a> : int, <a href="#fld-inverseiteration.seed">seed</a> : Word64.word} -&gt; 'a SparseMat.t -&gt; {
    value : real,
    vector : 'a Tensor.t,
    iterations : int,
    converged : bool
  }
  val <a href="#val-subspaceiteration">subspaceIteration</a> : {<a href="#fld-subspaceiteration.k">k</a> : int, <a href="#fld-subspaceiteration.tol">tol</a> : real, <a href="#fld-subspaceiteration.maxiter">maxIter</a> : int, <a href="#fld-subspaceiteration.seed">seed</a> : Word64.word} -&gt; 'a LinearOp.t -&gt; 'a eigsh_result
  datatype <a href="#type-feast_quadrature">feast_quadrature</a> =
      <a href="#con-feastgausslegendre">FeastGaussLegendre</a>
    | <a href="#con-feasttrapezoidal">FeastTrapezoidal</a>
    | <a href="#con-feastzolotarev">FeastZolotarev</a>
  datatype <a href="#type-feast_contour">feast_contour</a> =
      <a href="#con-feastinterval">FeastInterval</a> of {<a href="#fld-feastinterval.emin">emin</a> : real, <a href="#fld-feastinterval.emax">emax</a> : real}
    | <a href="#con-feastellipse">FeastEllipse</a> of {<a href="#fld-feastellipse.center">center</a> : TensorDtype.complex128, <a href="#fld-feastellipse.rx">rx</a> : real, <a href="#fld-feastellipse.ry">ry</a> : real, <a href="#fld-feastellipse.angle">angle</a> : real}
    | <a href="#con-feastpolygon">FeastPolygon</a> of TensorDtype.complex128 list
  datatype <a href="#type-feast_linear_solver">feast_linear_solver</a> =
      <a href="#con-feastdirectlu">FeastDirectLu</a>
    | <a href="#con-feastdirectldlt">FeastDirectLdlt</a>
    | <a href="#con-feastiterative">FeastIterative</a> of {<a href="#fld-feastiterative.tol">tol</a> : real, <a href="#fld-feastiterative.maxiter">maxIter</a> : int, <a href="#fld-feastiterative.restart">restart</a> : int}
  type <a href="#type-feast_options">feast_options</a> = {
    <a href="#fld-feast_options.m0">m0</a> : int,
    <a href="#fld-feast_options.numnodes">numNodes</a> : int,
    <a href="#fld-feast_options.quadrature">quadrature</a> : feast_quadrature,
    <a href="#fld-feast_options.linearsolver">linearSolver</a> : feast_linear_solver,
    <a href="#fld-feast_options.tol">tol</a> : real,
    <a href="#fld-feast_options.maxiter">maxIter</a> : int,
    <a href="#fld-feast_options.adaptive">adaptive</a> : bool,
    <a href="#fld-feast_options.seed">seed</a> : Word64.word,
    <a href="#fld-feast_options.limits">limits</a> : SparseLimits.t
  }
  val <a href="#val-defaultfeastoptions">defaultFeastOptions</a> : feast_options
  type 'a <a href="#type-feast_hermitian_result">feast_hermitian_result</a> = {
    <a href="#fld-feast_hermitian_result.values">values</a> : Tensor.f64,
    <a href="#fld-feast_hermitian_result.vectors">vectors</a> : 'a Tensor.t,
    <a href="#fld-feast_hermitian_result.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-feast_hermitian_result.count">count</a> : int,
    <a href="#fld-feast_hermitian_result.subspacedim">subspaceDim</a> : int,
    <a href="#fld-feast_hermitian_result.iterations">iterations</a> : int,
    <a href="#fld-feast_hermitian_result.converged">converged</a> : bool
  }
  type <a href="#type-feast_general_result">feast_general_result</a> = {
    <a href="#fld-feast_general_result.values">values</a> : Tensor.c128,
    <a href="#fld-feast_general_result.vectors">vectors</a> : Tensor.c128,
    <a href="#fld-feast_general_result.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-feast_general_result.count">count</a> : int,
    <a href="#fld-feast_general_result.subspacedim">subspaceDim</a> : int,
    <a href="#fld-feast_general_result.iterations">iterations</a> : int,
    <a href="#fld-feast_general_result.converged">converged</a> : bool
  }
  val <a href="#val-feasthermitian">feastHermitian</a> : feast_options -&gt; {<a href="#fld-feasthermitian.a">a</a> : 'a SparseMat.t, <a href="#fld-feasthermitian.emin">emin</a> : real, <a href="#fld-feasthermitian.emax">emax</a> : real} -&gt; 'a feast_hermitian_result
  val <a href="#val-feastgenhermitian">feastGenHermitian</a> : feast_options -&gt; {<a href="#fld-feastgenhermitian.a">a</a> : 'a SparseMat.t, <a href="#fld-feastgenhermitian.b">b</a> : 'a SparseMat.t, <a href="#fld-feastgenhermitian.emin">emin</a> : real, <a href="#fld-feastgenhermitian.emax">emax</a> : real} -&gt; 'a feast_hermitian_result
  val <a href="#val-feastgeneral">feastGeneral</a> : feast_options -&gt; {<a href="#fld-feastgeneral.a">a</a> : 'a SparseMat.t, <a href="#fld-feastgeneral.contour">contour</a> : feast_contour} -&gt; feast_general_result
  val <a href="#val-feastgengeneral">feastGenGeneral</a> : feast_options -&gt; {<a href="#fld-feastgengeneral.a">a</a> : 'a SparseMat.t, <a href="#fld-feastgengeneral.b">b</a> : 'a SparseMat.t, <a href="#fld-feastgengeneral.contour">contour</a> : feast_contour} -&gt; feast_general_result
  type <a href="#type-feast_state">feast_state</a>
  datatype <a href="#type-feast_action">feast_action</a> =
      <a href="#con-feastneedfactorize">FeastNeedFactorize</a> of {
        <a href="#fld-feastneedfactorize.state">state</a> : feast_state,
        <a href="#fld-feastneedfactorize.nodeindex">nodeIndex</a> : int,
        <a href="#fld-feastneedfactorize.shift">shift</a> : TensorDtype.complex128
      }
    | <a href="#con-feastneedsolve">FeastNeedSolve</a> of {
        <a href="#fld-feastneedsolve.state">state</a> : feast_state,
        <a href="#fld-feastneedsolve.nodeindex">nodeIndex</a> : int,
        <a href="#fld-feastneedsolve.shift">shift</a> : TensorDtype.complex128,
        <a href="#fld-feastneedsolve.adjoint">adjoint</a> : bool,
        <a href="#fld-feastneedsolve.rhs">rhs</a> : Tensor.c128
      }
    | <a href="#con-feastneedmatmula">FeastNeedMatMulA</a> of {
        <a href="#fld-feastneedmatmula.state">state</a> : feast_state,
        <a href="#fld-feastneedmatmula.vectors">vectors</a> : Tensor.c128
      }
    | <a href="#con-feastneedmatmulb">FeastNeedMatMulB</a> of {
        <a href="#fld-feastneedmatmulb.state">state</a> : feast_state,
        <a href="#fld-feastneedmatmulb.vectors">vectors</a> : Tensor.c128
      }
    | <a href="#con-feastdone">FeastDone</a> of feast_general_result
  datatype <a href="#type-feast_response">feast_response</a> =
      <a href="#con-feastfactorized">FeastFactorized</a>
    | <a href="#con-feastsolved">FeastSolved</a> of Tensor.c128
    | <a href="#con-feastmatmulresult">FeastMatMulResult</a> of Tensor.c128
  val <a href="#val-feastinit">feastInit</a> : feast_options -&gt; {<a href="#fld-feastinit.n">n</a> : int, <a href="#fld-feastinit.hermitian">hermitian</a> : bool, <a href="#fld-feastinit.generalized">generalized</a> : bool, <a href="#fld-feastinit.contour">contour</a> : feast_contour} -&gt; feast_action
  val <a href="#val-feaststep">feastStep</a> : feast_state -&gt; feast_response -&gt; feast_action
  datatype <a href="#type-pep_solver">pep_solver</a> =
      <a href="#con-pepshiftinvert">PepShiftInvert</a> of TensorDtype.complex128
    | <a href="#con-pepfeast">PepFeast</a> of {<a href="#fld-pepfeast.contour">contour</a> : feast_contour, <a href="#fld-pepfeast.feastopts">feastOpts</a> : feast_options}
  type <a href="#type-pep_options">pep_options</a> = {
    <a href="#fld-pep_options.k">k</a> : int,
    <a href="#fld-pep_options.which">which</a> : which_gen,
    <a href="#fld-pep_options.tol">tol</a> : real,
    <a href="#fld-pep_options.maxiter">maxIter</a> : int,
    <a href="#fld-pep_options.ncv">ncv</a> : int option,
    <a href="#fld-pep_options.solver">solver</a> : pep_solver,
    <a href="#fld-pep_options.seed">seed</a> : Word64.word,
    <a href="#fld-pep_options.limits">limits</a> : SparseLimits.t
  }
  val <a href="#val-defaultpepoptions">defaultPepOptions</a> : pep_options
  type <a href="#type-pep_result">pep_result</a> = {
    <a href="#fld-pep_result.values">values</a> : Tensor.c128,
    <a href="#fld-pep_result.vectors">vectors</a> : Tensor.c128,
    <a href="#fld-pep_result.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-pep_result.backwarderrors">backwardErrors</a> : Tensor.f64,
    <a href="#fld-pep_result.iterations">iterations</a> : int,
    <a href="#fld-pep_result.nconv">nconv</a> : int,
    <a href="#fld-pep_result.converged">converged</a> : bool
  }
  val <a href="#val-sparseqep">sparseQep</a> : pep_options -&gt; {<a href="#fld-sparseqep.m">m</a> : 'a SparseMat.t, <a href="#fld-sparseqep.c">c</a> : 'a SparseMat.t, <a href="#fld-sparseqep.k">k</a> : 'a SparseMat.t} -&gt; pep_result
  val <a href="#val-sparsepep">sparsePep</a> : pep_options -&gt; 'a SparseMat.t list -&gt; pep_result
  type <a href="#type-arnoldi_options">arnoldi_options</a> = {
    <a href="#fld-arnoldi_options.n">n</a> : int,
    <a href="#fld-arnoldi_options.k">k</a> : int,
    <a href="#fld-arnoldi_options.which">which</a> : which_gen,
    <a href="#fld-arnoldi_options.symmetric">symmetric</a> : bool,
    <a href="#fld-arnoldi_options.generalized">generalized</a> : bool,
    <a href="#fld-arnoldi_options.tol">tol</a> : real,
    <a href="#fld-arnoldi_options.maxiter">maxIter</a> : int,
    <a href="#fld-arnoldi_options.ncv">ncv</a> : int option,
    <a href="#fld-arnoldi_options.sigma">sigma</a> : TensorDtype.complex128 option,
    <a href="#fld-arnoldi_options.seed">seed</a> : Word64.word,
    <a href="#fld-arnoldi_options.limits">limits</a> : SparseLimits.t
  }
  val <a href="#val-defaultarnoldioptions">defaultArnoldiOptions</a> : int -&gt; arnoldi_options
  type 'a <a href="#type-arnoldi_state">arnoldi_state</a>
  datatype 'a <a href="#type-arnoldi_action">arnoldi_action</a> =
      <a href="#con-arnoldineedop">ArnoldiNeedOp</a> of {
        <a href="#fld-arnoldineedop.state">state</a> : 'a arnoldi_state,
        <a href="#fld-arnoldineedop.input">input</a> : 'a Tensor.t
      }
    | <a href="#con-arnoldineedb">ArnoldiNeedB</a> of {
        <a href="#fld-arnoldineedb.state">state</a> : 'a arnoldi_state,
        <a href="#fld-arnoldineedb.input">input</a> : 'a Tensor.t
      }
    | <a href="#con-arnoldidone">ArnoldiDone</a> of 'a eigs_result
  datatype 'a <a href="#type-arnoldi_response">arnoldi_response</a> =
      <a href="#con-arnoldiopresult">ArnoldiOpResult</a> of 'a Tensor.t
    | <a href="#con-arnoldibresult">ArnoldiBResult</a> of 'a Tensor.t
  val <a href="#val-arnoldiinit">arnoldiInit</a> : arnoldi_options -&gt; 'a TensorDtype.dtype -&gt; 'a arnoldi_action
  val <a href="#val-arnoldistep">arnoldiStep</a> : 'a arnoldi_state -&gt; 'a arnoldi_response -&gt; 'a arnoldi_action
end
</pre>

### <a name="type-which_sym"></a>`which_sym`

```sml
datatype which_sym =
    LargestMag
  | SmallestMag
  | LargestAlg
  | SmallestAlg
  | BothEnds
```

Target spectrum region for symmetric/Hermitian eigensolvers ([`eigsh`](#val-eigsh)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-largestmag"></a>`LargestMag` |  | Largest eigenvalues by magnitude `\|lambda\|` (or closest to `sigma` in shift-invert). |
| <a name="con-smallestmag"></a>`SmallestMag` |  | Smallest eigenvalues by magnitude `\|lambda\|`. |
| <a name="con-largestalg"></a>`LargestAlg` |  | Largest algebraic eigenvalues `lambda`. |
| <a name="con-smallestalg"></a>`SmallestAlg` |  | Smallest algebraic eigenvalues `lambda`. |
| <a name="con-bothends"></a>`BothEnds` |  | Alternating largest and smallest algebraic eigenvalues. |

### <a name="type-which_gen"></a>`which_gen`

```sml
datatype which_gen =
    LM
  | SM
  | LR
  | SR
  | LI
  | SI
```

Target spectrum region for general non-symmetric eigensolvers ([`eigs`](#val-eigs)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lm"></a>`LM` |  | Largest magnitude `\|lambda\|` (or closest to `sigma` when shift-inverted). |
| <a name="con-sm"></a>`SM` |  | Smallest magnitude `\|lambda\|`. |
| <a name="con-lr"></a>`LR` |  | Largest real part `Re(lambda)`. |
| <a name="con-sr"></a>`SR` |  | Smallest real part `Re(lambda)`. |
| <a name="con-li"></a>`LI` |  | Largest imaginary part `Im(lambda)`. |
| <a name="con-si"></a>`SI` |  | Smallest imaginary part `Im(lambda)`. |

### <a name="type-gen_mode"></a>`gen_mode`

```sml
datatype gen_mode =
    ModeRegular
  | ModeShiftInvert of real
  | ModeBuckling of real
  | ModeCayley of real
```

Spectral transformation mode for generalized symmetric/Hermitian eigenproblems `A x = lambda B x`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-moderegular"></a>`ModeRegular` |  | Standard or generalized `B^-1 A` mode without spectral shift. |
| <a name="con-modeshiftinvert"></a>`ModeShiftInvert` | `real` | Shift-and-invert `(A - sigma B)^-1 B` targeting eigenvalues near `sigma`. |
| <a name="con-modebuckling"></a>`ModeBuckling` | `real` | Buckling mode `(K - sigma K_G)^-1 K` for SPD `K`. |
| <a name="con-modecayley"></a>`ModeCayley` | `real` | Cayley spectral transformation `(A - sigma B)^-1 (A + sigma B)`. |

### <a name="type-eigsh_options"></a>`eigsh_options`

```sml
type eigsh_options = {
  k : int,
  which : which_sym,
  tol : real,
  maxIter : int,
  ncv : int option,
  mode : gen_mode,
  seed : Word64.word
}
```

Configuration options for Thick-Restart Lanczos ([`eigsh`](#val-eigsh) and [`eigshOp`](#val-eigshop)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigsh_options.k"></a>`k` | `int` | Number of desired eigenpairs (`>= 1`). |
| <a name="fld-eigsh_options.which"></a>`which` | `which_sym` | Target spectrum selector. |
| <a name="fld-eigsh_options.tol"></a>`tol` | `real` | Relative convergence tolerance (`>= 0.0`). |
| <a name="fld-eigsh_options.maxiter"></a>`maxIter` | `int` | Maximum restart cycles (`>= 1`). |
| <a name="fld-eigsh_options.ncv"></a>`ncv` | `int option` | Krylov subspace dimension (`k < ncv <= n` when `n > k`). |
| <a name="fld-eigsh_options.mode"></a>`mode` | `gen_mode` | Spectral transformation mode. |
| <a name="fld-eigsh_options.seed"></a>`seed` | `Word64.word` | Deterministic SplitMix64 seed for starting vector and restarts. |

### <a name="type-lobpcg_options"></a>`lobpcg_options`

```sml
type lobpcg_options = {
  k : int,
  largest : bool,
  tol : real,
  maxIter : int,
  seed : Word64.word
}
```

Configuration options for preconditioned block [`lobpcg`](#val-lobpcg).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lobpcg_options.k"></a>`k` | `int` | Number of desired eigenpairs (`>= 1`). |
| <a name="fld-lobpcg_options.largest"></a>`largest` | `bool` | If `true`, compute largest eigenvalues; otherwise smallest algebraic eigenvalues. |
| <a name="fld-lobpcg_options.tol"></a>`tol` | `real` | Residual convergence tolerance (`>= 0.0`). |
| <a name="fld-lobpcg_options.maxiter"></a>`maxIter` | `int` | Maximum block gradient iterations (`>= 1`). |
| <a name="fld-lobpcg_options.seed"></a>`seed` | `Word64.word` | Deterministic SplitMix64 seed when `x0 = NONE`. |

### <a name="type-eigs_options"></a>`eigs_options`

```sml
type eigs_options = {
  k : int,
  which : which_gen,
  tol : real,
  maxIter : int,
  ncv : int option,
  sigma : TensorDtype.complex128 option,
  seed : Word64.word
}
```

Configuration options for Krylov-Schur ([`eigs`](#val-eigs) and [`eigsOp`](#val-eigsop)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigs_options.k"></a>`k` | `int` | Number of desired eigenpairs (`>= 1`). |
| <a name="fld-eigs_options.which"></a>`which` | `which_gen` | Target spectrum selector ([`LM`](#con-lm), [`SM`](#con-sm), [`LR`](#con-lr), [`SR`](#con-sr), [`LI`](#con-li), [`SI`](#con-si)). |
| <a name="fld-eigs_options.tol"></a>`tol` | `real` | Relative convergence tolerance (`>= 0.0`). |
| <a name="fld-eigs_options.maxiter"></a>`maxIter` | `int` | Maximum Krylov-Schur restart cycles (`>= 1`). |
| <a name="fld-eigs_options.ncv"></a>`ncv` | `int option` | Krylov subspace dimension. |
| <a name="fld-eigs_options.sigma"></a>`sigma` | `TensorDtype.complex128 option` | Optional shift for shift-invert `(A - sigma B)^-1 B`. |
| <a name="fld-eigs_options.seed"></a>`seed` | `Word64.word` | Deterministic SplitMix64 seed for starting vector and restarts. |

### <a name="type-svd_which"></a>`svd_which`

```sml
datatype svd_which =
    SvdLargest
  | SvdSmallest
```

Target singular value spectrum selector for [`svds`](#val-svds) and [`svdsOp`](#val-svdsop).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-svdlargest"></a>`SvdLargest` |  | Compute the `k` largest singular triplets sorted descending. |
| <a name="con-svdsmallest"></a>`SvdSmallest` |  | Compute the `k` smallest singular triplets sorted ascending. |

### <a name="type-svds_options"></a>`svds_options`

```sml
type svds_options = {
  k : int,
  which : svd_which,
  tol : real,
  maxIter : int,
  ncv : int option,
  seed : Word64.word
}
```

Configuration options for Thick-Restart Golub-Kahan-Lanczos SVD ([`svds`](#val-svds) and [`svdsOp`](#val-svdsop)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svds_options.k"></a>`k` | `int` | Number of desired singular triplets (`>= 1`). |
| <a name="fld-svds_options.which"></a>`which` | `svd_which` | Largest or smallest singular triplets. |
| <a name="fld-svds_options.tol"></a>`tol` | `real` | Convergence tolerance (`>= 0.0`). |
| <a name="fld-svds_options.maxiter"></a>`maxIter` | `int` | Maximum restart cycles (`>= 1`). |
| <a name="fld-svds_options.ncv"></a>`ncv` | `int option` | Bidiagonal Krylov subspace dimension. |
| <a name="fld-svds_options.seed"></a>`seed` | `Word64.word` | Deterministic SplitMix64 seed. |

### <a name="type-eigsh_result"></a>`eigsh_result`

```sml
type 'a eigsh_result = {
  values : Tensor.f64,
  vectors : 'a Tensor.t,
  residuals : Tensor.f64,
  iterations : int,
  nconv : int,
  converged : bool
}
```

Symmetric/Hermitian eigensolver result containing real eigenvalues and `[n, k]` eigenvectors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigsh_result.values"></a>`values` | `Tensor.f64` | Real eigenvalues `[k]`. |
| <a name="fld-eigsh_result.vectors"></a>`vectors` | `'a Tensor.t` | Column eigenvectors `[n, k]`. |
| <a name="fld-eigsh_result.residuals"></a>`residuals` | `Tensor.f64` | True residual norms `\|\|A v_i - lambda_i B v_i\|\|_2` of shape `[k]`. |
| <a name="fld-eigsh_result.iterations"></a>`iterations` | `int` | Number of restart cycles or iterations executed. |
| <a name="fld-eigsh_result.nconv"></a>`nconv` | `int` | Number of eigenpairs satisfying tolerance `tol`. |
| <a name="fld-eigsh_result.converged"></a>`converged` | `bool` | `true` iff `nconv >= k`. |

### <a name="type-eigs_result"></a>`eigs_result`

```sml
type 'a eigs_result = {
  values : Tensor.c128,
  vectors : Tensor.c128,
  residuals : Tensor.f64,
  iterations : int,
  nconv : int,
  converged : bool
}
```

General non-symmetric eigensolver result containing `c128` eigenvalues and `[n, k]` eigenvectors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigs_result.values"></a>`values` | `Tensor.c128` | Complex eigenvalues `[k]`. |
| <a name="fld-eigs_result.vectors"></a>`vectors` | `Tensor.c128` | Complex column eigenvectors `[n, k]`. |
| <a name="fld-eigs_result.residuals"></a>`residuals` | `Tensor.f64` | True residual norms `\|\|A v_i - lambda_i B v_i\|\|_2` of shape `[k]`. |
| <a name="fld-eigs_result.iterations"></a>`iterations` | `int` | Number of Krylov-Schur cycles executed. |
| <a name="fld-eigs_result.nconv"></a>`nconv` | `int` | Number of eigenpairs satisfying tolerance `tol`. |
| <a name="fld-eigs_result.converged"></a>`converged` | `bool` | `true` iff `nconv >= k`. |

### <a name="type-svds_result"></a>`svds_result`

```sml
type 'a svds_result = {
  u : 'a Tensor.t,
  s : Tensor.f64,
  vh : 'a Tensor.t,
  residuals : Tensor.f64,
  iterations : int,
  nconv : int,
  converged : bool
}
```

Sparse SVD result containing `u : [m, k]`, `s : [k]`, and `vh : [k, n]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svds_result.u"></a>`u` | `'a Tensor.t` | Left singular vectors `[m, k]`. |
| <a name="fld-svds_result.s"></a>`s` | `Tensor.f64` | Singular values `[k]`. |
| <a name="fld-svds_result.vh"></a>`vh` | `'a Tensor.t` | Conjugate-transpose right singular vectors `[k, n]`. |
| <a name="fld-svds_result.residuals"></a>`residuals` | `Tensor.f64` | Combined singular triplet residual norms `[k]`. |
| <a name="fld-svds_result.iterations"></a>`iterations` | `int` | Number of bidiagonal restart cycles executed. |
| <a name="fld-svds_result.nconv"></a>`nconv` | `int` | Number of singular triplets satisfying tolerance `tol`. |
| <a name="fld-svds_result.converged"></a>`converged` | `bool` | `true` iff `nconv >= k`. |

### <a name="val-defaulteigshoptions"></a>`defaultEigshOptions`

```sml
val defaultEigshOptions : eigsh_options
```

Default [`eigsh`](#val-eigsh) options (`k = 6`, [`LargestMag`](#con-largestmag), `tol = 1e-8`, `maxIter = 1000`, [`ModeRegular`](#con-moderegular)).

### <a name="val-defaultlobpcgoptions"></a>`defaultLobpcgOptions`

```sml
val defaultLobpcgOptions : lobpcg_options
```

Default [`lobpcg`](#val-lobpcg) options (`k = 6`, `largest = true`, `tol = 1e-8`, `maxIter = 200`).

### <a name="val-defaulteigsoptions"></a>`defaultEigsOptions`

```sml
val defaultEigsOptions : eigs_options
```

Default [`eigs`](#val-eigs) options (`k = 6`, [`LM`](#con-lm), `tol = 1e-8`, `maxIter = 1000`, `sigma = NONE`).

### <a name="val-defaultsvdsoptions"></a>`defaultSvdsOptions`

```sml
val defaultSvdsOptions : svds_options
```

Default [`svds`](#val-svds) options (`k = 6`, [`SvdLargest`](#con-svdlargest), `tol = 1e-8`, `maxIter = 1000`).

## Symmetric / Hermitian Eigensolvers

### <a name="val-eigsh"></a>`eigsh`

```sml
val eigsh : eigsh_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigsh_result
```

`eigsh opts {a, b}` computes `k` eigenpairs of symmetric/Hermitian `A x = lambda B x` via Thick-Restart Lanczos.

Consults `SparseBackend.currentBackend().eigshF64` when `b = NONE`, `mode = ModeRegular`,
and dtype is `F64`. In `ModeShiftInvert sigma`, [`LargestMag`](#con-largestmag) targets eigenvalues closest to `sigma`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, or `NotPositiveDefinite`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigsh.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-eigsh.b"></a>`b` | `'a SparseMat.t option` |  |

### <a name="val-eigshop"></a>`eigshOp`

```sml
val eigshOp : eigsh_options -> {a : 'a LinearOp.t, bOp : 'a LinearOp.t option} -> 'a eigsh_result
```

`eigshOp opts {a, bOp}` computes `k` eigenpairs of matrix-free symmetric/Hermitian `a` via Thick-Restart Lanczos.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, `NonFiniteInput`, or `Breakdown`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigshop.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-eigshop.bop"></a>`bOp` | `'a LinearOp.t option` |  |

### <a name="val-lobpcg"></a>`lobpcg`

```sml
val lobpcg : lobpcg_options -> {a : 'a LinearOp.t, b : 'a LinearOp.t option, precond : 'a LinearOp.t option, x0 : 'a Tensor.t option} -> 'a eigsh_result
```

`lobpcg opts {a, b, precond, x0}` computes `k` extreme eigenpairs via preconditioned LOBPCG.

Uses `B`\-orthogonal Rayleigh-Ritz via [`Lapack.eighGen`](../../tensor/sig/LAPACK.md#val-eighgen) over `[X, W, P]` with soft locking.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lobpcg.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-lobpcg.b"></a>`b` | `'a LinearOp.t option` |  |
| <a name="fld-lobpcg.precond"></a>`precond` | `'a LinearOp.t option` |  |
| <a name="fld-lobpcg.x0"></a>`x0` | `'a Tensor.t option` |  |

## General Non-Symmetric Eigensolvers

### <a name="val-eigs"></a>`eigs`

```sml
val eigs : eigs_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigs_result
```

`eigs opts {a, b}` computes `k` eigenpairs of general `A x = lambda B x` via Stewart Krylov-Schur.

Consults `SparseBackend.currentBackend().eigsF64` when `b = NONE`, `sigma = NONE`, and dtype is `F64`.
Lifts real inputs to `C128` automatically when `sigma` has non-zero imaginary part.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, `NonFiniteInput`, or `SingularMatrix`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigs.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-eigs.b"></a>`b` | `'a SparseMat.t option` |  |

### <a name="val-eigsop"></a>`eigsOp`

```sml
val eigsOp : eigs_options -> {a : 'a LinearOp.t} -> 'a eigs_result
```

`eigsOp opts {a}` computes `k` eigenpairs of matrix-free `a` via Stewart Krylov-Schur.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigsop.a"></a>`a` | `'a LinearOp.t` |  |

## Sparse SVD &amp; Basic Spectral Iterations

### <a name="val-svds"></a>`svds`

```sml
val svds : svds_options -> 'a SparseMat.t -> 'a svds_result
```

`svds opts a` computes `k` singular triplets of sparse matrix `a` via Thick-Restart Golub-Kahan-Lanczos.

Returns `u : [m, k]`, `s : [k]` (descending for [`SvdLargest`](#con-svdlargest), ascending for [`SvdSmallest`](#con-svdsmallest)), and `vh : [k, n]`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `InvalidOption`, or `NonFiniteInput`).

### <a name="val-svdsop"></a>`svdsOp`

```sml
val svdsOp : svds_options -> 'a LinearOp.t -> 'a svds_result
```

`svdsOp opts linOp` computes `k` singular triplets of matrix-free `linOp` via Thick-Restart Golub-Kahan-Lanczos.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `InvalidOption`, `NonFiniteInput`, or `UnsupportedOperation`).

### <a name="val-svdsrandomized"></a>`svdsRandomized`

```sml
val svdsRandomized : {k : int, oversampling : int, nPowerIter : int, seed : Word64.word} -> 'a SparseMat.t -> {
  u : 'a Tensor.t,
  s : Tensor.f64,
  vh : 'a Tensor.t
}
```

`svdsRandomized opts a` computes rank-`k` truncated SVD via Halko-Martinsson-Tropp QR-stabilized power iterations.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svdsrandomized.k"></a>`k` | `int` |  |
| <a name="fld-svdsrandomized.oversampling"></a>`oversampling` | `int` |  |
| <a name="fld-svdsrandomized.npoweriter"></a>`nPowerIter` | `int` |  |
| <a name="fld-svdsrandomized.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-poweriteration"></a>`powerIteration`

```sml
val powerIteration : {tol : real, maxIter : int, seed : Word64.word} -> 'a LinearOp.t -> {
  value : real,
  vector : 'a Tensor.t,
  iterations : int,
  converged : bool
}
```

`powerIteration opts linOp` computes the dominant real eigenvalue and unit eigenvector of square `linOp`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-poweriteration.tol"></a>`tol` | `real` |  |
| <a name="fld-poweriteration.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-poweriteration.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-inverseiteration"></a>`inverseIteration`

```sml
val inverseIteration : {shift : real, tol : real, maxIter : int, seed : Word64.word} -> 'a SparseMat.t -> {
  value : real,
  vector : 'a Tensor.t,
  iterations : int,
  converged : bool
}
```

`inverseIteration opts a` computes the eigenvalue nearest `shift` and eigenvector of square `a`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `InvalidOption`, `NonFiniteInput`, or `SingularMatrix`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inverseiteration.shift"></a>`shift` | `real` |  |
| <a name="fld-inverseiteration.tol"></a>`tol` | `real` |  |
| <a name="fld-inverseiteration.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-inverseiteration.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-subspaceiteration"></a>`subspaceIteration`

```sml
val subspaceIteration : {k : int, tol : real, maxIter : int, seed : Word64.word} -> 'a LinearOp.t -> 'a eigsh_result
```

`subspaceIteration opts linOp` computes `k` dominant eigenpairs via QR-stabilized orthogonal subspace iteration.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subspaceiteration.k"></a>`k` | `int` |  |
| <a name="fld-subspaceiteration.tol"></a>`tol` | `real` |  |
| <a name="fld-subspaceiteration.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-subspaceiteration.seed"></a>`seed` | `Word64.word` |  |

## FEAST Contour-Integration Subspace Eigensolver (\`F12\` \`f12j\*\`)

### <a name="type-feast_quadrature"></a>`feast_quadrature`

```sml
datatype feast_quadrature =
    FeastGaussLegendre
  | FeastTrapezoidal
  | FeastZolotarev
```

Contour quadrature rule used to integrate the FEAST spectral projector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-feastgausslegendre"></a>`FeastGaussLegendre` |  | Polizzi Gauss-Legendre contour nodes on semicircular/elliptic arcs. |
| <a name="con-feasttrapezoidal"></a>`FeastTrapezoidal` |  | Midpoint trapezoidal rule achieving exponential convergence on ellipses. |
| <a name="con-feastzolotarev"></a>`FeastZolotarev` |  | Optimal Zolotarev rational filter via Jacobi elliptic functions on real intervals. |

### <a name="type-feast_contour"></a>`feast_contour`

```sml
datatype feast_contour =
    FeastInterval of {emin : real, emax : real}
  | FeastEllipse of {center : TensorDtype.complex128, rx : real, ry : real, angle : real}
  | FeastPolygon of TensorDtype.complex128 list
```

Closed spectral search region in the complex plane for FEAST eigensolvers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-feastinterval"></a>`FeastInterval` | `{emin : real, emax : real}` | Real interval `[emin, emax]` enclosed by a circle. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastinterval.emin"></a>`emin` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastinterval.emax"></a>`emax` | `real` |  |
| <a name="con-feastellipse"></a>`FeastEllipse` | `{center : TensorDtype.complex128, rx : real, ry : real, angle : real}` | Rotated ellipse centered at `center` with semi-axes `rx`, `ry`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastellipse.center"></a>`center` | `TensorDtype.complex128` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastellipse.rx"></a>`rx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastellipse.ry"></a>`ry` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastellipse.angle"></a>`angle` | `real` |  |
| <a name="con-feastpolygon"></a>`FeastPolygon` | `TensorDtype.complex128 list` | Counterclockwise simple closed polygon (`>= 3` vertices). |

### <a name="type-feast_linear_solver"></a>`feast_linear_solver`

```sml
datatype feast_linear_solver =
    FeastDirectLu
  | FeastDirectLdlt
  | FeastIterative of {tol : real, maxIter : int, restart : int}
```

Linear solver backend used for shifted systems `(z_k B - A) X = B Y` in FEAST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-feastdirectlu"></a>`FeastDirectLu` |  | Direct shifted [`SparseLu`](../str/SparseLu.md) factorized once and reused across iterations. |
| <a name="con-feastdirectldlt"></a>`FeastDirectLdlt` |  | Shifted [`SparseLdlt`](../str/SparseLdlt.md) for real Hermitian shifts, falling back to [`SparseLu`](../str/SparseLu.md). |
| <a name="con-feastiterative"></a>`FeastIterative` | `{tol : real, maxIter : int, restart : int}` | Matrix-free shifted GMRES via [`SparseKrylov.gmres`](../sig/SPARSE_KRYLOV.md#val-gmres). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastiterative.tol"></a>`tol` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastiterative.maxiter"></a>`maxIter` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastiterative.restart"></a>`restart` | `int` |  |

### <a name="type-feast_options"></a>`feast_options`

```sml
type feast_options = {
  m0 : int,
  numNodes : int,
  quadrature : feast_quadrature,
  linearSolver : feast_linear_solver,
  tol : real,
  maxIter : int,
  adaptive : bool,
  seed : Word64.word,
  limits : SparseLimits.t
}
```

Configuration options for FEAST contour-integration eigensolvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feast_options.m0"></a>`m0` | `int` | Initial subspace dimension guess `>= 1` (should exceed expected eigenvalue count). |
| <a name="fld-feast_options.numnodes"></a>`numNodes` | `int` | Quadrature nodes per half-contour (Hermitian) or full contour/edge. |
| <a name="fld-feast_options.quadrature"></a>`quadrature` | `feast_quadrature` | Contour quadrature rule ([`FeastGaussLegendre`](#con-feastgausslegendre), [`FeastTrapezoidal`](#con-feasttrapezoidal), or [`FeastZolotarev`](#con-feastzolotarev)). |
| <a name="fld-feast_options.linearsolver"></a>`linearSolver` | `feast_linear_solver` | Shifted linear system solver ([`FeastDirectLu`](#con-feastdirectlu), [`FeastDirectLdlt`](#con-feastdirectldlt), or [`FeastIterative`](#con-feastiterative)). |
| <a name="fld-feast_options.tol"></a>`tol` | `real` | Relative eigenpair residual convergence tolerance `>= 0.0`. |
| <a name="fld-feast_options.maxiter"></a>`maxIter` | `int` | Maximum FEAST subspace refinement iterations `>= 1`. |
| <a name="fld-feast_options.adaptive"></a>`adaptive` | `bool` | Automatically enlarge subspace `m0` if eigenvalue count fills subspace. |
| <a name="fld-feast_options.seed"></a>`seed` | `Word64.word` | Deterministic SplitMix64 seed for initial trial subspace `Y`. |
| <a name="fld-feast_options.limits"></a>`limits` | `SparseLimits.t` | Resource limits guarding dense subspace size and shifted factor fill. |

### <a name="val-defaultfeastoptions"></a>`defaultFeastOptions`

```sml
val defaultFeastOptions : feast_options
```

Default FEAST options (`m0 = 12`, `numNodes = 8`, [`FeastGaussLegendre`](#con-feastgausslegendre), [`FeastDirectLu`](#con-feastdirectlu), `tol = 1e-10`, `maxIter = 20`, `adaptive = true`).

### <a name="type-feast_hermitian_result"></a>`feast_hermitian_result`

```sml
type 'a feast_hermitian_result = {
  values : Tensor.f64,
  vectors : 'a Tensor.t,
  residuals : Tensor.f64,
  count : int,
  subspaceDim : int,
  iterations : int,
  converged : bool
}
```

Result record returned by Hermitian FEAST eigensolvers ([`feastHermitian`](#val-feasthermitian), [`feastGenHermitian`](#val-feastgenhermitian)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feast_hermitian_result.values"></a>`values` | `Tensor.f64` | Real eigenvalues `[count]` inside `[emin, emax]` sorted ascending. |
| <a name="fld-feast_hermitian_result.vectors"></a>`vectors` | `'a Tensor.t` | Column eigenvectors `[n, count]` matching `a`'s dtype. |
| <a name="fld-feast_hermitian_result.residuals"></a>`residuals` | `Tensor.f64` | True residual norms `\|\|A v_i - lambda_i B v_i\|\|_2` of shape `[count]`. |
| <a name="fld-feast_hermitian_result.count"></a>`count` | `int` | Number of eigenvalues found inside `[emin, emax]` (including multiplicities). |
| <a name="fld-feast_hermitian_result.subspacedim"></a>`subspaceDim` | `int` | Final subspace dimension used (may exceed initial `m0` when `adaptive = true`). |
| <a name="fld-feast_hermitian_result.iterations"></a>`iterations` | `int` | Number of FEAST subspace iterations executed. |
| <a name="fld-feast_hermitian_result.converged"></a>`converged` | `bool` | `true` iff all eigenvalues inside the interval reached `tol`. |

### <a name="type-feast_general_result"></a>`feast_general_result`

```sml
type feast_general_result = {
  values : Tensor.c128,
  vectors : Tensor.c128,
  residuals : Tensor.f64,
  count : int,
  subspaceDim : int,
  iterations : int,
  converged : bool
}
```

Result record returned by general non-Hermitian and reverse-communication FEAST eigensolvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feast_general_result.values"></a>`values` | `Tensor.c128` | Complex eigenvalues `[count]` inside the search contour. |
| <a name="fld-feast_general_result.vectors"></a>`vectors` | `Tensor.c128` | Complex column eigenvectors `[n, count]`. |
| <a name="fld-feast_general_result.residuals"></a>`residuals` | `Tensor.f64` | True residual norms `\|\|A v_i - lambda_i B v_i\|\|_2` of shape `[count]`. |
| <a name="fld-feast_general_result.count"></a>`count` | `int` | Number of eigenvalues found inside the contour. |
| <a name="fld-feast_general_result.subspacedim"></a>`subspaceDim` | `int` | Final subspace dimension used. |
| <a name="fld-feast_general_result.iterations"></a>`iterations` | `int` | Number of FEAST subspace iterations executed. |
| <a name="fld-feast_general_result.converged"></a>`converged` | `bool` | `true` iff all eigenvalues inside the contour reached `tol`. |

### <a name="val-feasthermitian"></a>`feastHermitian`

```sml
val feastHermitian : feast_options -> {a : 'a SparseMat.t, emin : real, emax : real} -> 'a feast_hermitian_result
```

`feastHermitian opts {a, emin, emax}` computes all eigenvalues of symmetric/Hermitian `a` in `[emin, emax]` via FEAST.

Uses conjugate-pair halving for real symmetric matrices and [`SparseLu.solveH`](../sig/SPARSE_LU.md#val-solveh)
reuse for complex Hermitian matrices.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `InvalidOption`,
`NonFiniteInput`, `NotSymmetric`, `NotHermitian`, `LimitExceeded`, or `SingularMatrix`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feasthermitian.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-feasthermitian.emin"></a>`emin` | `real` |  |
| <a name="fld-feasthermitian.emax"></a>`emax` | `real` |  |

### <a name="val-feastgenhermitian"></a>`feastGenHermitian`

```sml
val feastGenHermitian : feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, emin : real, emax : real} -> 'a feast_hermitian_result
```

`feastGenHermitian opts {a, b, emin, emax}` computes all eigenvalues of `A x = lambda B x` in `[emin, emax]` via FEAST.

Requires symmetric/Hermitian `a` and SPD/HPD `b`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, `LimitExceeded`, or `SingularMatrix`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feastgenhermitian.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-feastgenhermitian.b"></a>`b` | `'a SparseMat.t` |  |
| <a name="fld-feastgenhermitian.emin"></a>`emin` | `real` |  |
| <a name="fld-feastgenhermitian.emax"></a>`emax` | `real` |  |

### <a name="val-feastgeneral"></a>`feastGeneral`

```sml
val feastGeneral : feast_options -> {a : 'a SparseMat.t, contour : feast_contour} -> feast_general_result
```

`feastGeneral opts {a, contour}` computes all eigenvalues of general sparse `a` inside `contour` via FEAST.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `InvalidOption`,
`NonFiniteInput`, `LimitExceeded`, or `SingularMatrix`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feastgeneral.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-feastgeneral.contour"></a>`contour` | `feast_contour` |  |

### <a name="val-feastgengeneral"></a>`feastGenGeneral`

```sml
val feastGenGeneral : feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, contour : feast_contour} -> feast_general_result
```

`feastGenGeneral opts {a, b, contour}` computes all eigenvalues of general pencil `(a, b)` inside `contour` via FEAST.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, `NonFiniteInput`, `LimitExceeded`, or `SingularMatrix`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feastgengeneral.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-feastgengeneral.b"></a>`b` | `'a SparseMat.t` |  |
| <a name="fld-feastgengeneral.contour"></a>`contour` | `feast_contour` |  |

### <a name="type-feast_state"></a>`feast_state`

```sml
type feast_state
```

Opaque pure immutable step-state handle for reverse-communication FEAST (`f12jc`/`f12jd`).

### <a name="type-feast_action"></a>`feast_action`

```sml
datatype feast_action =
    FeastNeedFactorize of {
      state : feast_state,
      nodeIndex : int,
      shift : TensorDtype.complex128
    }
  | FeastNeedSolve of {
      state : feast_state,
      nodeIndex : int,
      shift : TensorDtype.complex128,
      adjoint : bool,
      rhs : Tensor.c128
    }
  | FeastNeedMatMulA of {
      state : feast_state,
      vectors : Tensor.c128
    }
  | FeastNeedMatMulB of {
      state : feast_state,
      vectors : Tensor.c128
    }
  | FeastDone of feast_general_result
```

Caller action requested by pure reverse-communication [`feastInit`](#val-feastinit) and [`feastStep`](#val-feaststep).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-feastneedfactorize"></a>`FeastNeedFactorize` | `{ state : feast_state, nodeIndex : int, shift : TensorDtype.complex128 }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastneedfactorize.state"></a>`state` | `feast_state` | Next immutable FEAST state awaiting [`FeastFactorized`](#con-feastfactorized). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastneedfactorize.nodeindex"></a>`nodeIndex` | `int` | Quadrature node index `0 .. numFactorNodes - 1`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastneedfactorize.shift"></a>`shift` | `TensorDtype.complex128` | Complex shift `z_k` for `(z_k B - A)`. |
| <a name="con-feastneedsolve"></a>`FeastNeedSolve` | `{ state : feast_state, nodeIndex : int, shift : TensorDtype.complex128, adjoint : bool, rhs : Tensor.c128 }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastneedsolve.state"></a>`state` | `feast_state` | Next immutable FEAST state awaiting [`FeastSolved`](#con-feastsolved). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastneedsolve.nodeindex"></a>`nodeIndex` | `int` | Quadrature node index identifying the shifted factor. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastneedsolve.shift"></a>`shift` | `TensorDtype.complex128` | Complex shift `z_k`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastneedsolve.adjoint"></a>`adjoint` | `bool` | If `true`, solve `(z_k B - A)^H X = rhs`; else `(z_k B - A) X = rhs`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastneedsolve.rhs"></a>`rhs` | `Tensor.c128` | Dense complex right-hand side matrix `[n, m0]`. |
| <a name="con-feastneedmatmula"></a>`FeastNeedMatMulA` | `{ state : feast_state, vectors : Tensor.c128 }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastneedmatmula.state"></a>`state` | `feast_state` | Next immutable FEAST state awaiting [`FeastMatMulResult`](#con-feastmatmulresult). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastneedmatmula.vectors"></a>`vectors` | `Tensor.c128` | Dense complex block `[n, r]` for which caller computes `A * vectors`. |
| <a name="con-feastneedmatmulb"></a>`FeastNeedMatMulB` | `{ state : feast_state, vectors : Tensor.c128 }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastneedmatmulb.state"></a>`state` | `feast_state` | Next immutable FEAST state awaiting [`FeastMatMulResult`](#con-feastmatmulresult). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-feastneedmatmulb.vectors"></a>`vectors` | `Tensor.c128` | Dense complex block `[n, r]` for which caller computes `B * vectors`. |
| <a name="con-feastdone"></a>`FeastDone` | `feast_general_result` | Final converged or terminated FEAST result. |

### <a name="type-feast_response"></a>`feast_response`

```sml
datatype feast_response =
    FeastFactorized
  | FeastSolved of Tensor.c128
  | FeastMatMulResult of Tensor.c128
```

Caller response answering the previous [`feast_action`](#type-feast_action).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-feastfactorized"></a>`FeastFactorized` |  | Confirms `(z_k B - A)` was factorized for [`FeastNeedFactorize`](#con-feastneedfactorize). |
| <a name="con-feastsolved"></a>`FeastSolved` | `Tensor.c128` | Solution matrix `X : [n, m0]` answering [`FeastNeedSolve`](#con-feastneedsolve). |
| <a name="con-feastmatmulresult"></a>`FeastMatMulResult` | `Tensor.c128` | Matrix product `A * V` or `B * V` answering [`FeastNeedMatMulA`](#con-feastneedmatmula)/`B`. |

### <a name="val-feastinit"></a>`feastInit`

```sml
val feastInit : feast_options -> {n : int, hermitian : bool, generalized : bool, contour : feast_contour} -> feast_action
```

`feastInit opts spec` initializes a pure immutable reverse-communication FEAST driver (`f12jc`).

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidOption` or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feastinit.n"></a>`n` | `int` |  |
| <a name="fld-feastinit.hermitian"></a>`hermitian` | `bool` |  |
| <a name="fld-feastinit.generalized"></a>`generalized` | `bool` |  |
| <a name="fld-feastinit.contour"></a>`contour` | `feast_contour` |  |

### <a name="val-feaststep"></a>`feastStep`

```sml
val feastStep : feast_state -> feast_response -> feast_action
```

`feastStep st resp` advances immutable FEAST state `st` with caller response `resp` (`f12jd`).

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidOption` or `DimensionMismatch`).

## Sparse Quadratic &amp; Polynomial Eigenproblems (\`F12\`)

### <a name="type-pep_solver"></a>`pep_solver`

```sml
datatype pep_solver =
    PepShiftInvert of TensorDtype.complex128
  | PepFeast of {contour : feast_contour, feastOpts : feast_options}
```

Linearization backend for [`sparseQep`](#val-sparseqep) and [`sparsePep`](#val-sparsepep).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pepshiftinvert"></a>`PepShiftInvert` | `TensorDtype.complex128` | Companion Schur-complement shift-invert [`eigsOp`](#val-eigsop) around `sigma`. |
| <a name="con-pepfeast"></a>`PepFeast` | `{contour : feast_contour, feastOpts : feast_options}` | Contour-integration FEAST on companion pencil. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pepfeast.contour"></a>`contour` | `feast_contour` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pepfeast.feastopts"></a>`feastOpts` | `feast_options` |  |

### <a name="type-pep_options"></a>`pep_options`

```sml
type pep_options = {
  k : int,
  which : which_gen,
  tol : real,
  maxIter : int,
  ncv : int option,
  solver : pep_solver,
  seed : Word64.word,
  limits : SparseLimits.t
}
```

Configuration options for sparse quadratic and polynomial eigensolvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pep_options.k"></a>`k` | `int` | Number of desired eigenpairs (`>= 1`) for [`PepShiftInvert`](#con-pepshiftinvert). |
| <a name="fld-pep_options.which"></a>`which` | `which_gen` | Spectrum ordering selector ([`LM`](#con-lm), [`SM`](#con-sm), [`LR`](#con-lr), [`SR`](#con-sr), [`LI`](#con-li), [`SI`](#con-si)). |
| <a name="fld-pep_options.tol"></a>`tol` | `real` | Residual convergence tolerance `>= 0.0`. |
| <a name="fld-pep_options.maxiter"></a>`maxIter` | `int` | Maximum solver cycles `>= 1`. |
| <a name="fld-pep_options.ncv"></a>`ncv` | `int option` | Optional Krylov subspace dimension for [`PepShiftInvert`](#con-pepshiftinvert). |
| <a name="fld-pep_options.solver"></a>`solver` | `pep_solver` | Companion solver strategy ([`PepShiftInvert`](#con-pepshiftinvert) or [`PepFeast`](#con-pepfeast)). |
| <a name="fld-pep_options.seed"></a>`seed` | `Word64.word` | Deterministic SplitMix64 seed. |
| <a name="fld-pep_options.limits"></a>`limits` | `SparseLimits.t` | Resource limits guarding companion matrix and factorization size. |

### <a name="val-defaultpepoptions"></a>`defaultPepOptions`

```sml
val defaultPepOptions : pep_options
```

Default sparse QEP/PEP options (`k = 6`, [`LM`](#con-lm), `tol = 1e-8`, `maxIter = 500`, `PepShiftInvert (0 + 0i)`).

### <a name="type-pep_result"></a>`pep_result`

```sml
type pep_result = {
  values : Tensor.c128,
  vectors : Tensor.c128,
  residuals : Tensor.f64,
  backwardErrors : Tensor.f64,
  iterations : int,
  nconv : int,
  converged : bool
}
```

Result record returned by [`sparseQep`](#val-sparseqep) and [`sparsePep`](#val-sparsepep).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pep_result.values"></a>`values` | `Tensor.c128` | Computed eigenvalues `[m]`. |
| <a name="fld-pep_result.vectors"></a>`vectors` | `Tensor.c128` | Unit right eigenvectors `[n, m]` of the original polynomial problem. |
| <a name="fld-pep_result.residuals"></a>`residuals` | `Tensor.f64` | Polynomial residual norms `\|\|P(lambda_i) x_i\|\|_2` of shape `[m]`. |
| <a name="fld-pep_result.backwarderrors"></a>`backwardErrors` | `Tensor.f64` | Tisseur normalized backward errors `[m]`. |
| <a name="fld-pep_result.iterations"></a>`iterations` | `int` | Total outer iterations executed. |
| <a name="fld-pep_result.nconv"></a>`nconv` | `int` | Number of eigenpairs meeting tolerance `tol`. |
| <a name="fld-pep_result.converged"></a>`converged` | `bool` | `true` iff target eigenpairs converged. |

### <a name="val-sparseqep"></a>`sparseQep`

```sml
val sparseQep : pep_options -> {m : 'a SparseMat.t, c : 'a SparseMat.t, k : 'a SparseMat.t} -> pep_result
```

`sparseQep opts {m, c, k}` solves sparse quadratic eigenproblem `(lambda^2 M + lambda C + K) x = 0`.

Uses companion linearization with `n x n` Schur-complement shift-invert [`eigsOp`](#val-eigsop)
or companion FEAST contour integration.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, `NonFiniteInput`, `LimitExceeded`, or `SingularMatrix`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sparseqep.m"></a>`m` | `'a SparseMat.t` |  |
| <a name="fld-sparseqep.c"></a>`c` | `'a SparseMat.t` |  |
| <a name="fld-sparseqep.k"></a>`k` | `'a SparseMat.t` |  |

### <a name="val-sparsepep"></a>`sparsePep`

```sml
val sparsePep : pep_options -> 'a SparseMat.t list -> pep_result
```

`sparsePep opts coeffs` solves sparse polynomial eigenproblem `(sum_j lambda^j A_j) x = 0` for `[A_0, ..., A_d]`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, `NonFiniteInput`, `LimitExceeded`, or `SingularMatrix`).

## Pure Step-State Reverse-Communication ARPACK-Style Driver (\`f12ac\`/\`f12ad\`/\`f12fc\`)

### <a name="type-arnoldi_options"></a>`arnoldi_options`

```sml
type arnoldi_options = {
  n : int,
  k : int,
  which : which_gen,
  symmetric : bool,
  generalized : bool,
  tol : real,
  maxIter : int,
  ncv : int option,
  sigma : TensorDtype.complex128 option,
  seed : Word64.word,
  limits : SparseLimits.t
}
```

Configuration options for pure step-state reverse-communication Arnoldi / Lanczos.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arnoldi_options.n"></a>`n` | `int` | Problem dimension `n >= 1`. |
| <a name="fld-arnoldi_options.k"></a>`k` | `int` | Desired number of eigenpairs `1 <= k < n` (or `k = n`). |
| <a name="fld-arnoldi_options.which"></a>`which` | `which_gen` | Target spectrum selector ([`LM`](#con-lm), [`SM`](#con-sm), [`LR`](#con-lr), [`SR`](#con-sr), [`LI`](#con-li), [`SI`](#con-si)). |
| <a name="fld-arnoldi_options.symmetric"></a>`symmetric` | `bool` | If `true`, run symmetric/Hermitian Lanczos; else general Krylov-Schur. |
| <a name="fld-arnoldi_options.generalized"></a>`generalized` | `bool` | If `true`, request [`ArnoldiNeedB`](#con-arnoldineedb) for `B`\-inner-product orthogonalization. |
| <a name="fld-arnoldi_options.tol"></a>`tol` | `real` | Relative Ritz residual tolerance `>= 0.0`. |
| <a name="fld-arnoldi_options.maxiter"></a>`maxIter` | `int` | Maximum restart cycles `>= 1`. |
| <a name="fld-arnoldi_options.ncv"></a>`ncv` | `int option` | Krylov subspace dimension (`k < ncv <= n` when `n > k`). |
| <a name="fld-arnoldi_options.sigma"></a>`sigma` | `TensorDtype.complex128 option` | Optional shift-invert shift `sigma` back-transforming `lambda = sigma + 1/mu`. |
| <a name="fld-arnoldi_options.seed"></a>`seed` | `Word64.word` | Deterministic SplitMix64 seed for starting vector and breakdown restarts. |
| <a name="fld-arnoldi_options.limits"></a>`limits` | `SparseLimits.t` | Resource limits guarding basis size. |

### <a name="val-defaultarnoldioptions"></a>`defaultArnoldiOptions`

```sml
val defaultArnoldiOptions : int -> arnoldi_options
```

`defaultArnoldiOptions n` returns default reverse-communication Arnoldi options for dimension `n`.

### <a name="type-arnoldi_state"></a>`arnoldi_state`

```sml
type 'a arnoldi_state
```

Opaque pure immutable reverse-communication Arnoldi / Lanczos state (zero `ref`s).

### <a name="type-arnoldi_action"></a>`arnoldi_action`

```sml
datatype 'a arnoldi_action =
    ArnoldiNeedOp of {
      state : 'a arnoldi_state,
      input : 'a Tensor.t
    }
  | ArnoldiNeedB of {
      state : 'a arnoldi_state,
      input : 'a Tensor.t
    }
  | ArnoldiDone of 'a eigs_result
```

Caller action requested by [`arnoldiInit`](#val-arnoldiinit) and [`arnoldiStep`](#val-arnoldistep) (maps to NAG `f12ac`/`f12fc` `irevcm`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-arnoldineedop"></a>`ArnoldiNeedOp` | `{ state : 'a arnoldi_state, input : 'a Tensor.t }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arnoldineedop.state"></a>`state` | `'a arnoldi_state` | Next immutable state awaiting [`ArnoldiOpResult`](#con-arnoldiopresult). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arnoldineedop.input"></a>`input` | `'a Tensor.t` | Vector `x` for which caller computes `y = OP * x`. |
| <a name="con-arnoldineedb"></a>`ArnoldiNeedB` | `{ state : 'a arnoldi_state, input : 'a Tensor.t }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arnoldineedb.state"></a>`state` | `'a arnoldi_state` | Next immutable state awaiting [`ArnoldiBResult`](#con-arnoldibresult). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arnoldineedb.input"></a>`input` | `'a Tensor.t` | Vector `x` for which caller computes `y = B * x`. |
| <a name="con-arnoldidone"></a>`ArnoldiDone` | `'a eigs_result` | Final eigenpair result record. |

### <a name="type-arnoldi_response"></a>`arnoldi_response`

```sml
datatype 'a arnoldi_response =
    ArnoldiOpResult of 'a Tensor.t
  | ArnoldiBResult of 'a Tensor.t
```

Caller response fulfilling [`ArnoldiNeedOp`](#con-arnoldineedop) or [`ArnoldiNeedB`](#con-arnoldineedb).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-arnoldiopresult"></a>`ArnoldiOpResult` | `'a Tensor.t` | Vector `y = OP * x` answering [`ArnoldiNeedOp`](#con-arnoldineedop). |
| <a name="con-arnoldibresult"></a>`ArnoldiBResult` | `'a Tensor.t` | Vector `y = B * x` answering [`ArnoldiNeedB`](#con-arnoldineedb). |

### <a name="val-arnoldiinit"></a>`arnoldiInit`

```sml
val arnoldiInit : arnoldi_options -> 'a TensorDtype.dtype -> 'a arnoldi_action
```

`arnoldiInit opts dt` starts a pure immutable reverse-communication Arnoldi/Lanczos driver (`f12ac`/`f12fc`).

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `InvalidOption`, or `LimitExceeded`).

### <a name="val-arnoldistep"></a>`arnoldiStep`

```sml
val arnoldiStep : 'a arnoldi_state -> 'a arnoldi_response -> 'a arnoldi_action
```

`arnoldiStep st resp` advances immutable Arnoldi state `st` with caller response `resp` (`f12ad`).

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidOption`, `InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`).

---

<sub>Generated by runedoc from lib/sparse/sparse\_eigen\_sig.sml; do not edit.</sub>
