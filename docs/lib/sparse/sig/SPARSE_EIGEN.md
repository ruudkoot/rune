# signature SPARSE_EIGEN

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_EIGEN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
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
[`lobpcg`](#val-lobpcg)), general non-symmetric Krylov-Schur eigensolver ([`eigs`](#val-eigs)), and
sparse SVD ([`svds`](#val-svds) Thick-Restart Golub-Kahan-Lanczos and [`svdsRandomized`](#val-svdsrandomized))
across `F64`, `F32`, `C128`, and `C64`.

External equivalents: SciPy scipy.sparse.linalg ([`eigsh`](#val-eigsh), [`eigs`](#val-eigs), [`lobpcg`](#val-lobpcg),
[`svds`](#val-svds)), ARPACK-NG, PROPACK, SLEPc, Julia Arpack.jl and KrylovKit.jl.

## Contents

[Symmetric / Hermitian Eigensolvers](#symmetric--hermitian-eigensolvers) &middot;
[General Non-Symmetric Eigensolvers](#general-non-symmetric-eigensolvers) &middot;
[Sparse SVD &amp; Basic Spectral Iterations](#sparse-svd--basic-spectral-iterations)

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

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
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

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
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

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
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

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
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

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`).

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

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `InvalidOption`, or `NonFiniteInput`).

### <a name="val-svdsop"></a>`svdsOp`

```sml
val svdsOp : svds_options -> 'a LinearOp.t -> 'a svds_result
```

`svdsOp opts linOp` computes `k` singular triplets of matrix-free `linOp` via Thick-Restart Golub-Kahan-Lanczos.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `InvalidOption`, `NonFiniteInput`, or `UnsupportedOperation`).

### <a name="val-svdsrandomized"></a>`svdsRandomized`

```sml
val svdsRandomized : {k : int, oversampling : int, nPowerIter : int, seed : Word64.word} -> 'a SparseMat.t -> {
  u : 'a Tensor.t,
  s : Tensor.f64,
  vh : 'a Tensor.t
}
```

`svdsRandomized opts a` computes rank-`k` truncated SVD via Halko-Martinsson-Tropp QR-stabilized power iterations.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `InvalidOption`, or `NonFiniteInput`).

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

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`).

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

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `InvalidOption`, `NonFiniteInput`, or `SingularMatrix`).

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

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subspaceiteration.k"></a>`k` | `int` |  |
| <a name="fld-subspaceiteration.tol"></a>`tol` | `real` |  |
| <a name="fld-subspaceiteration.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-subspaceiteration.seed"></a>`seed` | `Word64.word` |  |

---

<sub>Generated by runedoc from lib/sparse/sparse\_eigen\_sig.sml; do not edit.</sub>
