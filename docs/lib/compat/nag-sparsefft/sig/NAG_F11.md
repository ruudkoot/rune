# signature NAG_F11

[NAG Compatibility: Sparse Linear Algebra, FFT &amp; Wavelets](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_F11**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 60 of 60 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/sparsefft/nag\_f11\_sig.sml](../../../../../lib/compat/nag/sparsefft/nag_f11_sig.sml) |

## Synopsis

```sml
signature NAG_F11
structure NagF11 :> NAG_F11
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagF11`](../str/NagF11.md) | NAG Mark 31.1 Chapter F11 compatibility facade. | [lib/compat/nag/sparsefft/nag\_f11.sml](../../../../../lib/compat/nag/sparsefft/nag_f11.sml) |

NAG Mark 31.1 Chapter `F11` large-scale sparse linear systems compatibility
facade covering direct sparse LU/Cholesky, ILU/IC/AMG/Additive Schwarz
preconditioners, Krylov iterative solvers, pure reverse-communication
drivers, and CS/SCS matrix-vector utilities.

**Equivalents** NAG Mark 31.1 `F11` ([`f11bd`](#val-f11bd), [`f11be`](#val-f11be), [`f11bf`](#val-f11bf), [`f11da`](#val-f11da),
[`f11db`](#val-f11db), [`f11dc`](#val-f11dc), [`f11dd`](#val-f11dd), [`f11de`](#val-f11de), [`f11gd`](#val-f11gd), [`f11ge`](#val-f11ge), [`f11gf`](#val-f11gf), [`f11ja`](#val-f11ja),
[`f11jb`](#val-f11jb), [`f11jc`](#val-f11jc), [`f11md`](#val-f11md), [`f11me`](#val-f11me), [`f11mf`](#val-f11mf), [`f11mg`](#val-f11mg), [`f11xa`](#val-f11xa), [`f11xb`](#val-f11xb),
[`f11xe`](#val-f11xe), [`f11za`](#val-f11za), [`f11zb`](#val-f11zb)); [`SparseLu`](../../../sparse/str/SparseLu.md), [`SparseChol`](../../../sparse/str/SparseChol.md), [`SparseDirect`](../../../sparse/str/SparseDirect.md),
[`SparsePrecond`](../../../sparse/str/SparsePrecond.md), [`SparseKrylov`](../../../sparse/str/SparseKrylov.md), [`SparseKrylovRev`](../../../sparse/str/SparseKrylovRev.md).

## Contents

[Direct Sparse Solvers &amp; Condition Estimation (\`f11m\*\`, \`f11j\*\`)](#direct-sparse-solvers--condition-estimation-f11m-f11j) &middot;
[Preconditioners (ILU, IC, AMG, Additive / Restricted Schwarz)](#preconditioners-ilu-ic-amg-additive--restricted-schwarz) &middot;
[Black-Box &amp; Reverse-Communication Krylov Solvers (\`f11b\*\`, \`f11g\*\`, \`f11d\*\`)](#black-box--reverse-communication-krylov-solvers-f11b-f11g-f11d) &middot;
[CS / Symmetric-Storage SCS Matvec &amp; Canonical Sort (\`f11x\*\`, \`f11z\*\`)](#cs--symmetric-storage-scs-matvec--canonical-sort-f11x-f11z)

## Interface

<pre>
signature NAG_F11 =
sig
  type <a href="#type-lu_options">lu_options</a> = SparseLu.options
  type 'a <a href="#type-lu_factor">lu_factor</a> = 'a SparseLu.factor
  type <a href="#type-chol_options">chol_options</a> = SparseChol.options
  type 'a <a href="#type-chol_factor">chol_factor</a> = 'a SparseChol.factor
  type <a href="#type-precond_spec">precond_spec</a> = SparsePrecond.precond_spec
  type <a href="#type-schwarz_options">schwarz_options</a> = SparsePrecond.schwarz_options
  type 'a <a href="#type-schwarz_precond">schwarz_precond</a> = 'a SparsePrecond.schwarz_precond
  type <a href="#type-krylov_options">krylov_options</a> = SparseKrylov.options
  type 'a <a href="#type-solve_result">solve_result</a> = 'a SparseKrylov.solve_result
  type <a href="#type-rev_method">rev_method</a> = SparseKrylovRev.method
  type <a href="#type-rev_options">rev_options</a> = SparseKrylovRev.options
  type 'a <a href="#type-rev_state">rev_state</a> = 'a SparseKrylovRev.state
  type 'a <a href="#type-rev_action">rev_action</a> = 'a SparseKrylovRev.action
  type 'a <a href="#type-rev_response">rev_response</a> = 'a SparseKrylovRev.response
  val <a href="#val-f11md">f11md</a> : lu_options -&gt; 'a SparseMat.t -&gt; 'a lu_factor
  val <a href="#val-nag_sparse_lu_factor">nag_sparse_lu_factor</a> : lu_options -&gt; 'a SparseMat.t -&gt; 'a lu_factor
  val <a href="#val-f11me">f11me</a> : lu_options -&gt; 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_sparse_lu_solve">nag_sparse_lu_solve</a> : lu_options -&gt; 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f11mf">f11mf</a> : 'a lu_factor * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_sparse_lu_solve_with">nag_sparse_lu_solve_with</a> : 'a lu_factor * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f11mg">f11mg</a> : 'a SparseMat.t -&gt; real
  val <a href="#val-nag_sparse_condest">nag_sparse_condest</a> : 'a SparseMat.t -&gt; real
  val <a href="#val-f11ja">f11ja</a> : chol_options -&gt; 'a SparseMat.t -&gt; 'a chol_factor
  val <a href="#val-nag_sparse_chol_factor">nag_sparse_chol_factor</a> : chol_options -&gt; 'a SparseMat.t -&gt; 'a chol_factor
  val <a href="#val-f11jb">f11jb</a> : chol_options -&gt; 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_sparse_chol_solve">nag_sparse_chol_solve</a> : chol_options -&gt; 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f11da">f11da</a> : precond_spec -&gt; 'a SparseMat.t -&gt; 'a LinearOp.t
  val <a href="#val-nag_sparse_precond_build">nag_sparse_precond_build</a> : precond_spec -&gt; 'a SparseMat.t -&gt; 'a LinearOp.t
  val <a href="#val-f11dd">f11dd</a> : schwarz_options -&gt; 'a SparseMat.t -&gt; 'a schwarz_precond
  val <a href="#val-nag_sparse_schwarz_setup">nag_sparse_schwarz_setup</a> : schwarz_options -&gt; 'a SparseMat.t -&gt; 'a schwarz_precond
  val <a href="#val-f11de">f11de</a> : 'a schwarz_precond * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_sparse_schwarz_solve">nag_sparse_schwarz_solve</a> : 'a schwarz_precond * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f11db">f11db</a> : krylov_options -&gt; {<a href="#fld-f11db.a">a</a> : 'a LinearOp.t, <a href="#fld-f11db.b">b</a> : 'a Tensor.t, <a href="#fld-f11db.x0">x0</a> : 'a Tensor.t option, <a href="#fld-f11db.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-nag_sparse_gmres">nag_sparse_gmres</a> : krylov_options -&gt; {<a href="#fld-nag_sparse_gmres.a">a</a> : 'a LinearOp.t, <a href="#fld-nag_sparse_gmres.b">b</a> : 'a Tensor.t, <a href="#fld-nag_sparse_gmres.x0">x0</a> : 'a Tensor.t option, <a href="#fld-nag_sparse_gmres.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-f11dc">f11dc</a> : krylov_options -&gt; {<a href="#fld-f11dc.a">a</a> : 'a LinearOp.t, <a href="#fld-f11dc.b">b</a> : 'a Tensor.t, <a href="#fld-f11dc.x0">x0</a> : 'a Tensor.t option, <a href="#fld-f11dc.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-nag_sparse_bicgstabl">nag_sparse_bicgstabl</a> : krylov_options -&gt; {<a href="#fld-nag_sparse_bicgstabl.a">a</a> : 'a LinearOp.t, <a href="#fld-nag_sparse_bicgstabl.b">b</a> : 'a Tensor.t, <a href="#fld-nag_sparse_bicgstabl.x0">x0</a> : 'a Tensor.t option, <a href="#fld-nag_sparse_bicgstabl.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-f11jc">f11jc</a> : krylov_options -&gt; {<a href="#fld-f11jc.a">a</a> : 'a LinearOp.t, <a href="#fld-f11jc.b">b</a> : 'a Tensor.t, <a href="#fld-f11jc.x0">x0</a> : 'a Tensor.t option, <a href="#fld-f11jc.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-nag_sparse_cg">nag_sparse_cg</a> : krylov_options -&gt; {<a href="#fld-nag_sparse_cg.a">a</a> : 'a LinearOp.t, <a href="#fld-nag_sparse_cg.b">b</a> : 'a Tensor.t, <a href="#fld-nag_sparse_cg.x0">x0</a> : 'a Tensor.t option, <a href="#fld-nag_sparse_cg.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-f11bd">f11bd</a> : rev_options -&gt; {<a href="#fld-f11bd.b">b</a> : 'a Tensor.t, <a href="#fld-f11bd.x0">x0</a> : 'a Tensor.t option} -&gt; 'a rev_action
  val <a href="#val-nag_sparse_nonsym_rev_init">nag_sparse_nonsym_rev_init</a> : rev_options -&gt; {<a href="#fld-nag_sparse_nonsym_rev_init.b">b</a> : 'a Tensor.t, <a href="#fld-nag_sparse_nonsym_rev_init.x0">x0</a> : 'a Tensor.t option} -&gt; 'a rev_action
  val <a href="#val-f11be">f11be</a> : 'a rev_state -&gt; 'a rev_response -&gt; 'a rev_action
  val <a href="#val-nag_sparse_nonsym_rev_step">nag_sparse_nonsym_rev_step</a> : 'a rev_state -&gt; 'a rev_response -&gt; 'a rev_action
  val <a href="#val-f11bf">f11bf</a> : 'a rev_state -&gt; {<a href="#fld-f11bf.iteration">iteration</a> : int, <a href="#fld-f11bf.residualnorm">residualNorm</a> : real, <a href="#fld-f11bf.solution">solution</a> : 'a Tensor.t}
  val <a href="#val-nag_sparse_nonsym_rev_monitor">nag_sparse_nonsym_rev_monitor</a> : 'a rev_state -&gt; {<a href="#fld-nag_sparse_nonsym_rev_monitor.iteration">iteration</a> : int, <a href="#fld-nag_sparse_nonsym_rev_monitor.residualnorm">residualNorm</a> : real, <a href="#fld-nag_sparse_nonsym_rev_monitor.solution">solution</a> : 'a Tensor.t}
  val <a href="#val-f11gd">f11gd</a> : rev_options -&gt; {<a href="#fld-f11gd.b">b</a> : 'a Tensor.t, <a href="#fld-f11gd.x0">x0</a> : 'a Tensor.t option} -&gt; 'a rev_action
  val <a href="#val-nag_sparse_sym_rev_init">nag_sparse_sym_rev_init</a> : rev_options -&gt; {<a href="#fld-nag_sparse_sym_rev_init.b">b</a> : 'a Tensor.t, <a href="#fld-nag_sparse_sym_rev_init.x0">x0</a> : 'a Tensor.t option} -&gt; 'a rev_action
  val <a href="#val-f11ge">f11ge</a> : 'a rev_state -&gt; 'a rev_response -&gt; 'a rev_action
  val <a href="#val-nag_sparse_sym_rev_step">nag_sparse_sym_rev_step</a> : 'a rev_state -&gt; 'a rev_response -&gt; 'a rev_action
  val <a href="#val-f11gf">f11gf</a> : 'a rev_state -&gt; {<a href="#fld-f11gf.iteration">iteration</a> : int, <a href="#fld-f11gf.residualnorm">residualNorm</a> : real, <a href="#fld-f11gf.solution">solution</a> : 'a Tensor.t}
  val <a href="#val-nag_sparse_sym_rev_monitor">nag_sparse_sym_rev_monitor</a> : 'a rev_state -&gt; {<a href="#fld-nag_sparse_sym_rev_monitor.iteration">iteration</a> : int, <a href="#fld-nag_sparse_sym_rev_monitor.residualnorm">residualNorm</a> : real, <a href="#fld-nag_sparse_sym_rev_monitor.solution">solution</a> : 'a Tensor.t}
  val <a href="#val-f11xa">f11xa</a> : 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_sparse_matvec">nag_sparse_matvec</a> : 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f11xb">f11xb</a> : 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_sparse_matvec_t">nag_sparse_matvec_t</a> : 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f11xe">f11xe</a> : {<a href="#fld-f11xe.uplo">uplo</a> : Lapack.uplo} -&gt; 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_sparse_sym_matvec">nag_sparse_sym_matvec</a> : {<a href="#fld-nag_sparse_sym_matvec.uplo">uplo</a> : Lapack.uplo} -&gt; 'a SparseMat.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f11za">f11za</a> : 'a SparseMat.t -&gt; 'a SparseMat.t
  val <a href="#val-nag_sparse_sort_canonical">nag_sparse_sort_canonical</a> : 'a SparseMat.t -&gt; 'a SparseMat.t
  val <a href="#val-f11zb">f11zb</a> : {<a href="#fld-f11zb.uplo">uplo</a> : Lapack.uplo} -&gt; 'a SparseMat.t -&gt; 'a SparseMat.t
  val <a href="#val-nag_sparse_sym_sort">nag_sparse_sym_sort</a> : {<a href="#fld-nag_sparse_sym_sort.uplo">uplo</a> : Lapack.uplo} -&gt; 'a SparseMat.t -&gt; 'a SparseMat.t
end
</pre>

### <a name="type-lu_options"></a>`lu_options`

```sml
type lu_options = SparseLu.options
```

Sparse LU options ([`SparseLu.options`](../../../sparse/sig/SPARSE_LU.md#type-options)).

### <a name="type-lu_factor"></a>`lu_factor`

```sml
type 'a lu_factor = 'a SparseLu.factor
```

Sparse LU numeric factor (`'a SparseLu.factor`).

### <a name="type-chol_options"></a>`chol_options`

```sml
type chol_options = SparseChol.options
```

Sparse Cholesky options ([`SparseChol.options`](../../../sparse/sig/SPARSE_CHOL.md#type-options)).

### <a name="type-chol_factor"></a>`chol_factor`

```sml
type 'a chol_factor = 'a SparseChol.factor
```

Sparse Cholesky numeric factor (`'a SparseChol.factor`).

### <a name="type-precond_spec"></a>`precond_spec`

```sml
type precond_spec = SparsePrecond.precond_spec
```

Preconditioner specification ([`SparsePrecond.precond_spec`](../../../sparse/sig/SPARSE_PRECOND.md#type-precond_spec)).

### <a name="type-schwarz_options"></a>`schwarz_options`

```sml
type schwarz_options = SparsePrecond.schwarz_options
```

Additive / Restricted Schwarz options ([`SparsePrecond.schwarz_options`](../../../sparse/sig/SPARSE_PRECOND.md#type-schwarz_options)).

### <a name="type-schwarz_precond"></a>`schwarz_precond`

```sml
type 'a schwarz_precond = 'a SparsePrecond.schwarz_precond
```

Opaque Schwarz preconditioner handle (`'a SparsePrecond.schwarz_precond`).

### <a name="type-krylov_options"></a>`krylov_options`

```sml
type krylov_options = SparseKrylov.options
```

Krylov solver options ([`SparseKrylov.options`](../../../sparse/sig/SPARSE_KRYLOV.md#type-options)).

### <a name="type-solve_result"></a>`solve_result`

```sml
type 'a solve_result = 'a SparseKrylov.solve_result
```

Krylov solve result (`'a SparseKrylov.solve_result`).

### <a name="type-rev_method"></a>`rev_method`

```sml
type rev_method = SparseKrylovRev.method
```

Reverse-communication Krylov method ([`SparseKrylovRev.method`](../../../sparse/sig/SPARSE_KRYLOV_REV.md#type-method)).

### <a name="type-rev_options"></a>`rev_options`

```sml
type rev_options = SparseKrylovRev.options
```

Reverse-communication options ([`SparseKrylovRev.options`](../../../sparse/sig/SPARSE_KRYLOV_REV.md#type-options)).

### <a name="type-rev_state"></a>`rev_state`

```sml
type 'a rev_state = 'a SparseKrylovRev.state
```

Pure immutable reverse-communication state (`'a SparseKrylovRev.state`).

### <a name="type-rev_action"></a>`rev_action`

```sml
type 'a rev_action = 'a SparseKrylovRev.action
```

Reverse-communication requested action (`'a SparseKrylovRev.action`).

### <a name="type-rev_response"></a>`rev_response`

```sml
type 'a rev_response = 'a SparseKrylovRev.response
```

Reverse-communication caller response (`'a SparseKrylovRev.response`).

## Direct Sparse Solvers &amp; Condition Estimation (\`f11m\*\`, \`f11j\*\`)

### <a name="val-f11md"></a>`f11md`

```sml
val f11md : lu_options -> 'a SparseMat.t -> 'a lu_factor
```

`f11md opts a` computes symbolic and numeric sparse LU factorization of `a`.

**Equivalents** NAG [`f11md`](#val-f11md) ([`nag_sparse_lu_factor`](#val-nag_sparse_lu_factor)); [`SparseLu.analyze`](../../../sparse/sig/SPARSE_LU.md#val-analyze) / [`SparseLu.factorize`](../../../sparse/sig/SPARSE_LU.md#val-factorize).

### <a name="val-nag_sparse_lu_factor"></a>`nag_sparse_lu_factor`

```sml
val nag_sparse_lu_factor : lu_options -> 'a SparseMat.t -> 'a lu_factor
```

`nag_sparse_lu_factor opts a` computes sparse LU factorization ([`f11md`](#val-f11md)).

### <a name="val-f11me"></a>`f11me`

```sml
val f11me : lu_options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`f11me opts (a, b)` factorizes `a` via sparse LU and solves `A x = b`.

**Equivalents** NAG [`f11me`](#val-f11me) ([`nag_sparse_lu_solve`](#val-nag_sparse_lu_solve)); [`SparseLu.solve`](../../../sparse/sig/SPARSE_LU.md#val-solve).

### <a name="val-nag_sparse_lu_solve"></a>`nag_sparse_lu_solve`

```sml
val nag_sparse_lu_solve : lu_options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_sparse_lu_solve opts (a, b)` solves `A x = b` via sparse LU ([`f11me`](#val-f11me)).

### <a name="val-f11mf"></a>`f11mf`

```sml
val f11mf : 'a lu_factor * 'a Tensor.t -> 'a Tensor.t
```

`f11mf (fac, b)` solves `A x = b` using an existing sparse LU factor `fac`.

**Equivalents** NAG [`f11mf`](#val-f11mf) ([`nag_sparse_lu_solve_with`](#val-nag_sparse_lu_solve_with)); [`SparseLu.solveVec`](../../../sparse/sig/SPARSE_LU.md#val-solvevec).

### <a name="val-nag_sparse_lu_solve_with"></a>`nag_sparse_lu_solve_with`

```sml
val nag_sparse_lu_solve_with : 'a lu_factor * 'a Tensor.t -> 'a Tensor.t
```

`nag_sparse_lu_solve_with (fac, b)` solves with sparse LU factor ([`f11mf`](#val-f11mf)).

### <a name="val-f11mg"></a>`f11mg`

```sml
val f11mg : 'a SparseMat.t -> real
```

`f11mg a` estimates the 1-norm condition number `kappa_1(A)` of sparse square `a`.

**Equivalents** NAG [`f11mg`](#val-f11mg) ([`nag_sparse_condest`](#val-nag_sparse_condest)); [`SparseDirect.condest`](../../../sparse/sig/SPARSE_DIRECT.md#val-condest).

### <a name="val-nag_sparse_condest"></a>`nag_sparse_condest`

```sml
val nag_sparse_condest : 'a SparseMat.t -> real
```

`nag_sparse_condest a` estimates sparse 1-norm condition number ([`f11mg`](#val-f11mg)).

### <a name="val-f11ja"></a>`f11ja`

```sml
val f11ja : chol_options -> 'a SparseMat.t -> 'a chol_factor
```

`f11ja opts a` computes sparse Cholesky factorization of SPD/HPD `a`.

**Equivalents** NAG [`f11ja`](#val-f11ja) ([`nag_sparse_chol_factor`](#val-nag_sparse_chol_factor)); [`SparseChol.analyze`](../../../sparse/sig/SPARSE_CHOL.md#val-analyze) / [`SparseChol.factorize`](../../../sparse/sig/SPARSE_CHOL.md#val-factorize).

### <a name="val-nag_sparse_chol_factor"></a>`nag_sparse_chol_factor`

```sml
val nag_sparse_chol_factor : chol_options -> 'a SparseMat.t -> 'a chol_factor
```

`nag_sparse_chol_factor opts a` computes sparse Cholesky factorization ([`f11ja`](#val-f11ja)).

### <a name="val-f11jb"></a>`f11jb`

```sml
val f11jb : chol_options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`f11jb opts (a, b)` solves SPD/HPD sparse system `A x = b` via Cholesky.

**Equivalents** NAG [`f11jb`](#val-f11jb) ([`nag_sparse_chol_solve`](#val-nag_sparse_chol_solve)); [`SparseChol.solve`](../../../sparse/sig/SPARSE_CHOL.md#val-solve).

### <a name="val-nag_sparse_chol_solve"></a>`nag_sparse_chol_solve`

```sml
val nag_sparse_chol_solve : chol_options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_sparse_chol_solve opts (a, b)` solves SPD/HPD system via Cholesky ([`f11jb`](#val-f11jb)).

## Preconditioners (ILU, IC, AMG, Additive / Restricted Schwarz)

### <a name="val-f11da"></a>`f11da`

```sml
val f11da : precond_spec -> 'a SparseMat.t -> 'a LinearOp.t
```

`f11da spec a` builds preconditioner `M^-1` specified by `spec` for square `a`.

**Equivalents** NAG [`f11da`](#val-f11da) ([`nag_sparse_precond_build`](#val-nag_sparse_precond_build)); [`SparsePrecond.build`](../../../sparse/sig/SPARSE_PRECOND.md#val-build).

### <a name="val-nag_sparse_precond_build"></a>`nag_sparse_precond_build`

```sml
val nag_sparse_precond_build : precond_spec -> 'a SparseMat.t -> 'a LinearOp.t
```

`nag_sparse_precond_build spec a` builds sparse preconditioner ([`f11da`](#val-f11da)).

### <a name="val-f11dd"></a>`f11dd`

```sml
val f11dd : schwarz_options -> 'a SparseMat.t -> 'a schwarz_precond
```

`f11dd opts a` constructs an overlapping Additive/Restricted Schwarz preconditioner for `a`.

**Equivalents** NAG [`f11dd`](#val-f11dd) ([`nag_sparse_schwarz_setup`](#val-nag_sparse_schwarz_setup)); [`SparsePrecond.setupSchwarz`](../../../sparse/sig/SPARSE_PRECOND.md#val-setupschwarz).

### <a name="val-nag_sparse_schwarz_setup"></a>`nag_sparse_schwarz_setup`

```sml
val nag_sparse_schwarz_setup : schwarz_options -> 'a SparseMat.t -> 'a schwarz_precond
```

`nag_sparse_schwarz_setup opts a` builds Additive/Restricted Schwarz preconditioner ([`f11dd`](#val-f11dd)).

### <a name="val-f11de"></a>`f11de`

```sml
val f11de : 'a schwarz_precond * 'a Tensor.t -> 'a Tensor.t
```

`f11de (sp, b)` applies Schwarz preconditioner `sp` to vector `b`.

**Equivalents** NAG [`f11de`](#val-f11de) ([`nag_sparse_schwarz_solve`](#val-nag_sparse_schwarz_solve)); [`SparsePrecond.schwarzSolve`](../../../sparse/sig/SPARSE_PRECOND.md#val-schwarzsolve).

### <a name="val-nag_sparse_schwarz_solve"></a>`nag_sparse_schwarz_solve`

```sml
val nag_sparse_schwarz_solve : 'a schwarz_precond * 'a Tensor.t -> 'a Tensor.t
```

`nag_sparse_schwarz_solve (sp, b)` applies Schwarz preconditioner ([`f11de`](#val-f11de)).

## Black-Box &amp; Reverse-Communication Krylov Solvers (\`f11b\*\`, \`f11g\*\`, \`f11d\*\`)

### <a name="val-f11db"></a>`f11db`

```sml
val f11db : krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`f11db opts args` solves general sparse system `A x = b` via restarted GMRES.

**Equivalents** NAG [`f11db`](#val-f11db) ([`nag_sparse_gmres`](#val-nag_sparse_gmres)); [`SparseKrylov.gmres`](../../../sparse/sig/SPARSE_KRYLOV.md#val-gmres).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f11db.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-f11db.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-f11db.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-f11db.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-nag_sparse_gmres"></a>`nag_sparse_gmres`

```sml
val nag_sparse_gmres : krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`nag_sparse_gmres opts args` solves general system via GMRES ([`f11db`](#val-f11db)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sparse_gmres.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-nag_sparse_gmres.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-nag_sparse_gmres.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-nag_sparse_gmres.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-f11dc"></a>`f11dc`

```sml
val f11dc : krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`f11dc opts args` solves general sparse system `A x = b` via Bi-CGSTAB(`ell`).

**Equivalents** NAG [`f11dc`](#val-f11dc) ([`nag_sparse_bicgstabl`](#val-nag_sparse_bicgstabl)); [`SparseKrylov.bicgstabL`](../../../sparse/sig/SPARSE_KRYLOV.md#val-bicgstabl).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f11dc.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-f11dc.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-f11dc.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-f11dc.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-nag_sparse_bicgstabl"></a>`nag_sparse_bicgstabl`

```sml
val nag_sparse_bicgstabl : krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`nag_sparse_bicgstabl opts args` solves general system via Bi-CGSTAB(`ell`) ([`f11dc`](#val-f11dc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sparse_bicgstabl.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-nag_sparse_bicgstabl.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-nag_sparse_bicgstabl.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-nag_sparse_bicgstabl.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-f11jc"></a>`f11jc`

```sml
val f11jc : krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`f11jc opts args` solves symmetric/Hermitian SPD system `A x = b` via Preconditioned CG.

**Equivalents** NAG [`f11jc`](#val-f11jc) ([`nag_sparse_cg`](#val-nag_sparse_cg)); [`SparseKrylov.cg`](../../../sparse/sig/SPARSE_KRYLOV.md#val-cg).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f11jc.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-f11jc.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-f11jc.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-f11jc.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-nag_sparse_cg"></a>`nag_sparse_cg`

```sml
val nag_sparse_cg : krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`nag_sparse_cg opts args` solves SPD/HPD system via CG ([`f11jc`](#val-f11jc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sparse_cg.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-nag_sparse_cg.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-nag_sparse_cg.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-nag_sparse_cg.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-f11bd"></a>`f11bd`

```sml
val f11bd : rev_options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a rev_action
```

`f11bd opts {b, x0}` initializes pure reverse-communication non-symmetric Krylov solver (`Rgmres`/`Cgs`/`BiCgStabL`/`Tfqmr`).

**Equivalents** NAG [`f11bd`](#val-f11bd) ([`nag_sparse_nonsym_rev_init`](#val-nag_sparse_nonsym_rev_init)); [`SparseKrylovRev.init`](../../../sparse/sig/SPARSE_KRYLOV_REV.md#val-init).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f11bd.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-f11bd.x0"></a>`x0` | `'a Tensor.t option` |  |

### <a name="val-nag_sparse_nonsym_rev_init"></a>`nag_sparse_nonsym_rev_init`

```sml
val nag_sparse_nonsym_rev_init : rev_options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a rev_action
```

`nag_sparse_nonsym_rev_init opts args` starts non-symmetric reverse-comm solver ([`f11bd`](#val-f11bd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sparse_nonsym_rev_init.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-nag_sparse_nonsym_rev_init.x0"></a>`x0` | `'a Tensor.t option` |  |

### <a name="val-f11be"></a>`f11be`

```sml
val f11be : 'a rev_state -> 'a rev_response -> 'a rev_action
```

`f11be st resp` advances non-symmetric reverse-communication Krylov state `st`.

**Equivalents** NAG [`f11be`](#val-f11be) ([`nag_sparse_nonsym_rev_step`](#val-nag_sparse_nonsym_rev_step)); [`SparseKrylovRev.step`](../../../sparse/sig/SPARSE_KRYLOV_REV.md#val-step).

### <a name="val-nag_sparse_nonsym_rev_step"></a>`nag_sparse_nonsym_rev_step`

```sml
val nag_sparse_nonsym_rev_step : 'a rev_state -> 'a rev_response -> 'a rev_action
```

`nag_sparse_nonsym_rev_step st resp` steps non-symmetric reverse-comm solver ([`f11be`](#val-f11be)).

### <a name="val-f11bf"></a>`f11bf`

```sml
val f11bf : 'a rev_state -> {iteration : int, residualNorm : real, solution : 'a Tensor.t}
```

`f11bf st` inspects `{iteration, residualNorm, solution}` of a reverse-communication Krylov state.

**Equivalents** NAG [`f11bf`](#val-f11bf) ([`nag_sparse_nonsym_rev_monitor`](#val-nag_sparse_nonsym_rev_monitor)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f11bf.iteration"></a>`iteration` | `int` |  |
| <a name="fld-f11bf.residualnorm"></a>`residualNorm` | `real` |  |
| <a name="fld-f11bf.solution"></a>`solution` | `'a Tensor.t` |  |

### <a name="val-nag_sparse_nonsym_rev_monitor"></a>`nag_sparse_nonsym_rev_monitor`

```sml
val nag_sparse_nonsym_rev_monitor : 'a rev_state -> {iteration : int, residualNorm : real, solution : 'a Tensor.t}
```

`nag_sparse_nonsym_rev_monitor st` inspects non-symmetric reverse-comm state ([`f11bf`](#val-f11bf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sparse_nonsym_rev_monitor.iteration"></a>`iteration` | `int` |  |
| <a name="fld-nag_sparse_nonsym_rev_monitor.residualnorm"></a>`residualNorm` | `real` |  |
| <a name="fld-nag_sparse_nonsym_rev_monitor.solution"></a>`solution` | `'a Tensor.t` |  |

### <a name="val-f11gd"></a>`f11gd`

```sml
val f11gd : rev_options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a rev_action
```

`f11gd opts {b, x0}` initializes pure reverse-communication symmetric/Hermitian Krylov solver (`Cg`/`Symmlq`/`Minres`).

**Equivalents** NAG [`f11gd`](#val-f11gd) ([`nag_sparse_sym_rev_init`](#val-nag_sparse_sym_rev_init)); [`SparseKrylovRev.init`](../../../sparse/sig/SPARSE_KRYLOV_REV.md#val-init).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f11gd.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-f11gd.x0"></a>`x0` | `'a Tensor.t option` |  |

### <a name="val-nag_sparse_sym_rev_init"></a>`nag_sparse_sym_rev_init`

```sml
val nag_sparse_sym_rev_init : rev_options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a rev_action
```

`nag_sparse_sym_rev_init opts args` starts symmetric reverse-comm solver ([`f11gd`](#val-f11gd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sparse_sym_rev_init.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-nag_sparse_sym_rev_init.x0"></a>`x0` | `'a Tensor.t option` |  |

### <a name="val-f11ge"></a>`f11ge`

```sml
val f11ge : 'a rev_state -> 'a rev_response -> 'a rev_action
```

`f11ge st resp` advances symmetric reverse-communication Krylov state `st`.

**Equivalents** NAG [`f11ge`](#val-f11ge) ([`nag_sparse_sym_rev_step`](#val-nag_sparse_sym_rev_step)); [`SparseKrylovRev.step`](../../../sparse/sig/SPARSE_KRYLOV_REV.md#val-step).

### <a name="val-nag_sparse_sym_rev_step"></a>`nag_sparse_sym_rev_step`

```sml
val nag_sparse_sym_rev_step : 'a rev_state -> 'a rev_response -> 'a rev_action
```

`nag_sparse_sym_rev_step st resp` steps symmetric reverse-comm solver ([`f11ge`](#val-f11ge)).

### <a name="val-f11gf"></a>`f11gf`

```sml
val f11gf : 'a rev_state -> {iteration : int, residualNorm : real, solution : 'a Tensor.t}
```

`f11gf st` inspects `{iteration, residualNorm, solution}` of symmetric reverse-comm state `st`.

**Equivalents** NAG [`f11gf`](#val-f11gf) ([`nag_sparse_sym_rev_monitor`](#val-nag_sparse_sym_rev_monitor)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f11gf.iteration"></a>`iteration` | `int` |  |
| <a name="fld-f11gf.residualnorm"></a>`residualNorm` | `real` |  |
| <a name="fld-f11gf.solution"></a>`solution` | `'a Tensor.t` |  |

### <a name="val-nag_sparse_sym_rev_monitor"></a>`nag_sparse_sym_rev_monitor`

```sml
val nag_sparse_sym_rev_monitor : 'a rev_state -> {iteration : int, residualNorm : real, solution : 'a Tensor.t}
```

`nag_sparse_sym_rev_monitor st` inspects symmetric reverse-comm state ([`f11gf`](#val-f11gf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sparse_sym_rev_monitor.iteration"></a>`iteration` | `int` |  |
| <a name="fld-nag_sparse_sym_rev_monitor.residualnorm"></a>`residualNorm` | `real` |  |
| <a name="fld-nag_sparse_sym_rev_monitor.solution"></a>`solution` | `'a Tensor.t` |  |

## CS / Symmetric-Storage SCS Matvec &amp; Canonical Sort (\`f11x\*\`, \`f11z\*\`)

### <a name="val-f11xa"></a>`f11xa`

```sml
val f11xa : 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`f11xa (a, x)` computes sparse matrix-vector product `A * x`.

**Equivalents** NAG [`f11xa`](#val-f11xa) ([`nag_sparse_matvec`](#val-nag_sparse_matvec)); [`SparseMat.matVec`](../../../sparse/sig/SPARSE_MAT.md#val-matvec).

### <a name="val-nag_sparse_matvec"></a>`nag_sparse_matvec`

```sml
val nag_sparse_matvec : 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_sparse_matvec (a, x)` computes sparse matrix-vector product ([`f11xa`](#val-f11xa)).

### <a name="val-f11xb"></a>`f11xb`

```sml
val f11xb : 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`f11xb (a, y)` computes transposed sparse matrix-vector product `A^T * y`.

**Equivalents** NAG [`f11xb`](#val-f11xb) ([`nag_sparse_matvec_t`](#val-nag_sparse_matvec_t)); [`SparseMat.matVecT`](../../../sparse/sig/SPARSE_MAT.md#val-matvect).

### <a name="val-nag_sparse_matvec_t"></a>`nag_sparse_matvec_t`

```sml
val nag_sparse_matvec_t : 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_sparse_matvec_t (a, y)` computes transposed sparse matvec ([`f11xb`](#val-f11xb)).

### <a name="val-f11xe"></a>`f11xe`

```sml
val f11xe : {uplo : Lapack.uplo} -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`f11xe {uplo} (tri, x)` computes full symmetric `A * x` from triangular SCS matrix `tri`.

**Equivalents** NAG [`f11xe`](#val-f11xe) ([`nag_sparse_sym_matvec`](#val-nag_sparse_sym_matvec)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f11xe.uplo"></a>`uplo` | `Lapack.uplo` |  |

### <a name="val-nag_sparse_sym_matvec"></a>`nag_sparse_sym_matvec`

```sml
val nag_sparse_sym_matvec : {uplo : Lapack.uplo} -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_sparse_sym_matvec {uplo} (tri, x)` computes symmetric SCS matvec ([`f11xe`](#val-f11xe)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sparse_sym_matvec.uplo"></a>`uplo` | `Lapack.uplo` |  |

### <a name="val-f11za"></a>`f11za`

```sml
val f11za : 'a SparseMat.t -> 'a SparseMat.t
```

`f11za a` sorts indices and sums duplicate entries into canonical sparse representation.

**Equivalents** NAG [`f11za`](#val-f11za) ([`nag_sparse_sort_canonical`](#val-nag_sparse_sort_canonical)); [`SparseMat.canonicalize`](../../../sparse/sig/SPARSE_MAT.md#val-canonicalize).

### <a name="val-nag_sparse_sort_canonical"></a>`nag_sparse_sort_canonical`

```sml
val nag_sparse_sort_canonical : 'a SparseMat.t -> 'a SparseMat.t
```

`nag_sparse_sort_canonical a` canonicalizes sparse matrix ([`f11za`](#val-f11za)).

### <a name="val-f11zb"></a>`f11zb`

```sml
val f11zb : {uplo : Lapack.uplo} -> 'a SparseMat.t -> 'a SparseMat.t
```

`f11zb {uplo} a` restricts `a` to triangle `uplo` and sorts into canonical SCS storage.

**Equivalents** NAG [`f11zb`](#val-f11zb) ([`nag_sparse_sym_sort`](#val-nag_sparse_sym_sort)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f11zb.uplo"></a>`uplo` | `Lapack.uplo` |  |

### <a name="val-nag_sparse_sym_sort"></a>`nag_sparse_sym_sort`

```sml
val nag_sparse_sym_sort : {uplo : Lapack.uplo} -> 'a SparseMat.t -> 'a SparseMat.t
```

`nag_sparse_sym_sort {uplo} a` canonicalizes symmetric-storage triangle ([`f11zb`](#val-f11zb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sparse_sym_sort.uplo"></a>`uplo` | `Lapack.uplo` |  |

---

<sub>Generated by runedoc from lib/compat/nag/sparsefft/nag\_f11\_sig.sml; do not edit.</sub>
