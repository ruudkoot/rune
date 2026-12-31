# signature NAG_F12

[NAG Compatibility: Sparse Linear Algebra, FFT &amp; Wavelets](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_F12**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 55 of 55 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/sparsefft/nag\_f12\_sig.sml](../../../../../lib/compat/nag/sparsefft/nag_f12_sig.sml) |

## Synopsis

```sml
signature NAG_F12
structure NagF12 :> NAG_F12
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagF12`](../str/NagF12.md) | NAG Mark 31.1 Chapter F12 compatibility facade. | [lib/compat/nag/sparsefft/nag\_f12.sml](../../../../../lib/compat/nag/sparsefft/nag_f12.sml) |

NAG Mark 31.1 Chapter `F12` large-scale sparse eigenvalue problems
compatibility facade covering ARPACK-style Thick-Restart Lanczos /
Krylov-Schur, pure reverse-communication Arnoldi/FEAST drivers, FEAST
contour integration, sparse QEP/PEP, and sparse SVD.

**Equivalents** NAG Mark 31.1 `F12` ([`f12aa`](#val-f12aa), [`f12ab`](#val-f12ab), [`f12ac`](#val-f12ac), [`f12ad`](#val-f12ad),
[`f12fa`](#val-f12fa), [`f12fb`](#val-f12fb), [`f12fc`](#val-f12fc), [`f12fd`](#val-f12fd), [`f12fe`](#val-f12fe), [`f12ja`](#val-f12ja), [`f12jb`](#val-f12jb), [`f12jc`](#val-f12jc),
[`f12jd`](#val-f12jd), [`f12je`](#val-f12je), [`f12jf`](#val-f12jf), [`f12jg`](#val-f12jg), [`f12ka`](#val-f12ka), [`f12kb`](#val-f12kb)); [`SparseEigen`](../../../sparse/str/SparseEigen.md).

## Contents

[ARPACK-Style Symmetric &amp; General Sparse Eigensolvers (\`f12a\*\`-\`f12f\*\`)](#arpack-style-symmetric--general-sparse-eigensolvers-f12a-f12f) &middot;
[FEAST Contour-Integration Subspace Eigensolver (\`f12j\*\`)](#feast-contour-integration-subspace-eigensolver-f12j) &middot;
[Sparse Quadratic &amp; Polynomial Eigenproblems (\`f12k\*\`)](#sparse-quadratic--polynomial-eigenproblems-f12k)

## Interface

<pre>
signature NAG_F12 =
sig
  type <a href="#type-eigsh_options">eigsh_options</a> = SparseEigen.eigsh_options
  type <a href="#type-eigs_options">eigs_options</a> = SparseEigen.eigs_options
  type <a href="#type-svds_options">svds_options</a> = SparseEigen.svds_options
  type 'a <a href="#type-eigsh_result">eigsh_result</a> = 'a SparseEigen.eigsh_result
  type 'a <a href="#type-eigs_result">eigs_result</a> = 'a SparseEigen.eigs_result
  type 'a <a href="#type-svds_result">svds_result</a> = 'a SparseEigen.svds_result
  type <a href="#type-arnoldi_options">arnoldi_options</a> = SparseEigen.arnoldi_options
  type 'a <a href="#type-arnoldi_state">arnoldi_state</a> = 'a SparseEigen.arnoldi_state
  type 'a <a href="#type-arnoldi_action">arnoldi_action</a> = 'a SparseEigen.arnoldi_action
  type 'a <a href="#type-arnoldi_response">arnoldi_response</a> = 'a SparseEigen.arnoldi_response
  type <a href="#type-feast_contour">feast_contour</a> = SparseEigen.feast_contour
  type <a href="#type-feast_options">feast_options</a> = SparseEigen.feast_options
  type 'a <a href="#type-feast_hermitian_result">feast_hermitian_result</a> = 'a SparseEigen.feast_hermitian_result
  type <a href="#type-feast_general_result">feast_general_result</a> = SparseEigen.feast_general_result
  type <a href="#type-feast_state">feast_state</a> = SparseEigen.feast_state
  type <a href="#type-feast_action">feast_action</a> = SparseEigen.feast_action
  type <a href="#type-feast_response">feast_response</a> = SparseEigen.feast_response
  type <a href="#type-pep_options">pep_options</a> = SparseEigen.pep_options
  type <a href="#type-pep_result">pep_result</a> = SparseEigen.pep_result
  val <a href="#val-f12aa">f12aa</a> : eigsh_options
  val <a href="#val-nag_sparse_sym_eig_opts">nag_sparse_sym_eig_opts</a> : eigsh_options
  val <a href="#val-f12ab">f12ab</a> : eigsh_options -&gt; {<a href="#fld-f12ab.a">a</a> : 'a SparseMat.t, <a href="#fld-f12ab.b">b</a> : 'a SparseMat.t option} -&gt; 'a eigsh_result
  val <a href="#val-nag_sparse_sym_eig_solve">nag_sparse_sym_eig_solve</a> : eigsh_options -&gt; {<a href="#fld-nag_sparse_sym_eig_solve.a">a</a> : 'a SparseMat.t, <a href="#fld-nag_sparse_sym_eig_solve.b">b</a> : 'a SparseMat.t option} -&gt; 'a eigsh_result
  val <a href="#val-f12ac">f12ac</a> : arnoldi_options -&gt; 'a TensorDtype.dtype -&gt; 'a arnoldi_action
  val <a href="#val-nag_sparse_sym_arnoldi_init">nag_sparse_sym_arnoldi_init</a> : arnoldi_options -&gt; 'a TensorDtype.dtype -&gt; 'a arnoldi_action
  val <a href="#val-f12ad">f12ad</a> : 'a arnoldi_state -&gt; 'a arnoldi_response -&gt; 'a arnoldi_action
  val <a href="#val-nag_sparse_sym_arnoldi_step">nag_sparse_sym_arnoldi_step</a> : 'a arnoldi_state -&gt; 'a arnoldi_response -&gt; 'a arnoldi_action
  val <a href="#val-f12fa">f12fa</a> : eigs_options
  val <a href="#val-nag_sparse_gen_eig_opts">nag_sparse_gen_eig_opts</a> : eigs_options
  val <a href="#val-f12fb">f12fb</a> : eigs_options -&gt; {<a href="#fld-f12fb.a">a</a> : 'a SparseMat.t, <a href="#fld-f12fb.b">b</a> : 'a SparseMat.t option} -&gt; 'a eigs_result
  val <a href="#val-nag_sparse_gen_eig_solve">nag_sparse_gen_eig_solve</a> : eigs_options -&gt; {<a href="#fld-nag_sparse_gen_eig_solve.a">a</a> : 'a SparseMat.t, <a href="#fld-nag_sparse_gen_eig_solve.b">b</a> : 'a SparseMat.t option} -&gt; 'a eigs_result
  val <a href="#val-f12fc">f12fc</a> : arnoldi_options -&gt; 'a TensorDtype.dtype -&gt; 'a arnoldi_action
  val <a href="#val-nag_sparse_gen_arnoldi_init">nag_sparse_gen_arnoldi_init</a> : arnoldi_options -&gt; 'a TensorDtype.dtype -&gt; 'a arnoldi_action
  val <a href="#val-f12fd">f12fd</a> : 'a arnoldi_state -&gt; 'a arnoldi_response -&gt; 'a arnoldi_action
  val <a href="#val-nag_sparse_gen_arnoldi_step">nag_sparse_gen_arnoldi_step</a> : 'a arnoldi_state -&gt; 'a arnoldi_response -&gt; 'a arnoldi_action
  val <a href="#val-f12fe">f12fe</a> : svds_options -&gt; 'a SparseMat.t -&gt; 'a svds_result
  val <a href="#val-nag_sparse_svd">nag_sparse_svd</a> : svds_options -&gt; 'a SparseMat.t -&gt; 'a svds_result
  val <a href="#val-f12ja">f12ja</a> : feast_options
  val <a href="#val-nag_feast_default_opts">nag_feast_default_opts</a> : feast_options
  val <a href="#val-f12jb">f12jb</a> : feast_options -&gt; {<a href="#fld-f12jb.a">a</a> : 'a SparseMat.t, <a href="#fld-f12jb.emin">emin</a> : real, <a href="#fld-f12jb.emax">emax</a> : real} -&gt; 'a feast_hermitian_result
  val <a href="#val-nag_feast_hermitian">nag_feast_hermitian</a> : feast_options -&gt; {<a href="#fld-nag_feast_hermitian.a">a</a> : 'a SparseMat.t, <a href="#fld-nag_feast_hermitian.emin">emin</a> : real, <a href="#fld-nag_feast_hermitian.emax">emax</a> : real} -&gt; 'a feast_hermitian_result
  val <a href="#val-f12jc">f12jc</a> : feast_options -&gt; {<a href="#fld-f12jc.n">n</a> : int, <a href="#fld-f12jc.hermitian">hermitian</a> : bool, <a href="#fld-f12jc.generalized">generalized</a> : bool, <a href="#fld-f12jc.contour">contour</a> : feast_contour} -&gt; feast_action
  val <a href="#val-nag_feast_rev_init">nag_feast_rev_init</a> : feast_options -&gt; {<a href="#fld-nag_feast_rev_init.n">n</a> : int, <a href="#fld-nag_feast_rev_init.hermitian">hermitian</a> : bool, <a href="#fld-nag_feast_rev_init.generalized">generalized</a> : bool, <a href="#fld-nag_feast_rev_init.contour">contour</a> : feast_contour} -&gt; feast_action
  val <a href="#val-f12jd">f12jd</a> : feast_state -&gt; feast_response -&gt; feast_action
  val <a href="#val-nag_feast_rev_step">nag_feast_rev_step</a> : feast_state -&gt; feast_response -&gt; feast_action
  val <a href="#val-f12je">f12je</a> : feast_options -&gt; {<a href="#fld-f12je.a">a</a> : 'a SparseMat.t, <a href="#fld-f12je.b">b</a> : 'a SparseMat.t, <a href="#fld-f12je.emin">emin</a> : real, <a href="#fld-f12je.emax">emax</a> : real} -&gt; 'a feast_hermitian_result
  val <a href="#val-nag_feast_gen_hermitian">nag_feast_gen_hermitian</a> : feast_options -&gt; {<a href="#fld-nag_feast_gen_hermitian.a">a</a> : 'a SparseMat.t, <a href="#fld-nag_feast_gen_hermitian.b">b</a> : 'a SparseMat.t, <a href="#fld-nag_feast_gen_hermitian.emin">emin</a> : real, <a href="#fld-nag_feast_gen_hermitian.emax">emax</a> : real} -&gt; 'a feast_hermitian_result
  val <a href="#val-f12jf">f12jf</a> : feast_options -&gt; {<a href="#fld-f12jf.a">a</a> : 'a SparseMat.t, <a href="#fld-f12jf.contour">contour</a> : feast_contour} -&gt; feast_general_result
  val <a href="#val-nag_feast_general">nag_feast_general</a> : feast_options -&gt; {<a href="#fld-nag_feast_general.a">a</a> : 'a SparseMat.t, <a href="#fld-nag_feast_general.contour">contour</a> : feast_contour} -&gt; feast_general_result
  val <a href="#val-f12jg">f12jg</a> : feast_options -&gt; {<a href="#fld-f12jg.a">a</a> : 'a SparseMat.t, <a href="#fld-f12jg.b">b</a> : 'a SparseMat.t, <a href="#fld-f12jg.contour">contour</a> : feast_contour} -&gt; feast_general_result
  val <a href="#val-nag_feast_gen_general">nag_feast_gen_general</a> : feast_options -&gt; {<a href="#fld-nag_feast_gen_general.a">a</a> : 'a SparseMat.t, <a href="#fld-nag_feast_gen_general.b">b</a> : 'a SparseMat.t, <a href="#fld-nag_feast_gen_general.contour">contour</a> : feast_contour} -&gt; feast_general_result
  val <a href="#val-f12ka">f12ka</a> : pep_options -&gt; {<a href="#fld-f12ka.m">m</a> : 'a SparseMat.t, <a href="#fld-f12ka.c">c</a> : 'a SparseMat.t, <a href="#fld-f12ka.k">k</a> : 'a SparseMat.t} -&gt; pep_result
  val <a href="#val-nag_sparse_qep">nag_sparse_qep</a> : pep_options -&gt; {<a href="#fld-nag_sparse_qep.m">m</a> : 'a SparseMat.t, <a href="#fld-nag_sparse_qep.c">c</a> : 'a SparseMat.t, <a href="#fld-nag_sparse_qep.k">k</a> : 'a SparseMat.t} -&gt; pep_result
  val <a href="#val-f12kb">f12kb</a> : pep_options -&gt; 'a SparseMat.t list -&gt; pep_result
  val <a href="#val-nag_sparse_pep">nag_sparse_pep</a> : pep_options -&gt; 'a SparseMat.t list -&gt; pep_result
end
</pre>

### <a name="type-eigsh_options"></a>`eigsh_options`

```sml
type eigsh_options = SparseEigen.eigsh_options
```

Symmetric/Hermitian eigensolver options ([`SparseEigen.eigsh_options`](../../../sparse/sig/SPARSE_EIGEN.md#type-eigsh_options)).

### <a name="type-eigs_options"></a>`eigs_options`

```sml
type eigs_options = SparseEigen.eigs_options
```

General non-symmetric eigensolver options ([`SparseEigen.eigs_options`](../../../sparse/sig/SPARSE_EIGEN.md#type-eigs_options)).

### <a name="type-svds_options"></a>`svds_options`

```sml
type svds_options = SparseEigen.svds_options
```

Sparse SVD options ([`SparseEigen.svds_options`](../../../sparse/sig/SPARSE_EIGEN.md#type-svds_options)).

### <a name="type-eigsh_result"></a>`eigsh_result`

```sml
type 'a eigsh_result = 'a SparseEigen.eigsh_result
```

Symmetric/Hermitian eigenpair result (`'a SparseEigen.eigsh_result`).

### <a name="type-eigs_result"></a>`eigs_result`

```sml
type 'a eigs_result = 'a SparseEigen.eigs_result
```

General non-symmetric eigenpair result (`'a SparseEigen.eigs_result`).

### <a name="type-svds_result"></a>`svds_result`

```sml
type 'a svds_result = 'a SparseEigen.svds_result
```

Sparse SVD result (`'a SparseEigen.svds_result`).

### <a name="type-arnoldi_options"></a>`arnoldi_options`

```sml
type arnoldi_options = SparseEigen.arnoldi_options
```

Reverse-communication Arnoldi options ([`SparseEigen.arnoldi_options`](../../../sparse/sig/SPARSE_EIGEN.md#type-arnoldi_options)).

### <a name="type-arnoldi_state"></a>`arnoldi_state`

```sml
type 'a arnoldi_state = 'a SparseEigen.arnoldi_state
```

Pure immutable reverse-communication Arnoldi state (`'a SparseEigen.arnoldi_state`).

### <a name="type-arnoldi_action"></a>`arnoldi_action`

```sml
type 'a arnoldi_action = 'a SparseEigen.arnoldi_action
```

Reverse-communication Arnoldi action (`'a SparseEigen.arnoldi_action`).

### <a name="type-arnoldi_response"></a>`arnoldi_response`

```sml
type 'a arnoldi_response = 'a SparseEigen.arnoldi_response
```

Reverse-communication Arnoldi response (`'a SparseEigen.arnoldi_response`).

### <a name="type-feast_contour"></a>`feast_contour`

```sml
type feast_contour = SparseEigen.feast_contour
```

FEAST contour specification ([`SparseEigen.feast_contour`](../../../sparse/sig/SPARSE_EIGEN.md#type-feast_contour)).

### <a name="type-feast_options"></a>`feast_options`

```sml
type feast_options = SparseEigen.feast_options
```

FEAST options ([`SparseEigen.feast_options`](../../../sparse/sig/SPARSE_EIGEN.md#type-feast_options)).

### <a name="type-feast_hermitian_result"></a>`feast_hermitian_result`

```sml
type 'a feast_hermitian_result = 'a SparseEigen.feast_hermitian_result
```

Hermitian FEAST result (`'a SparseEigen.feast_hermitian_result`).

### <a name="type-feast_general_result"></a>`feast_general_result`

```sml
type feast_general_result = SparseEigen.feast_general_result
```

General FEAST result ([`SparseEigen.feast_general_result`](../../../sparse/sig/SPARSE_EIGEN.md#type-feast_general_result)).

### <a name="type-feast_state"></a>`feast_state`

```sml
type feast_state = SparseEigen.feast_state
```

Pure immutable reverse-communication FEAST state ([`SparseEigen.feast_state`](../../../sparse/sig/SPARSE_EIGEN.md#type-feast_state)).

### <a name="type-feast_action"></a>`feast_action`

```sml
type feast_action = SparseEigen.feast_action
```

Reverse-communication FEAST action ([`SparseEigen.feast_action`](../../../sparse/sig/SPARSE_EIGEN.md#type-feast_action)).

### <a name="type-feast_response"></a>`feast_response`

```sml
type feast_response = SparseEigen.feast_response
```

Reverse-communication FEAST response ([`SparseEigen.feast_response`](../../../sparse/sig/SPARSE_EIGEN.md#type-feast_response)).

### <a name="type-pep_options"></a>`pep_options`

```sml
type pep_options = SparseEigen.pep_options
```

Sparse QEP/PEP options ([`SparseEigen.pep_options`](../../../sparse/sig/SPARSE_EIGEN.md#type-pep_options)).

### <a name="type-pep_result"></a>`pep_result`

```sml
type pep_result = SparseEigen.pep_result
```

Sparse QEP/PEP result ([`SparseEigen.pep_result`](../../../sparse/sig/SPARSE_EIGEN.md#type-pep_result)).

## ARPACK-Style Symmetric &amp; General Sparse Eigensolvers (\`f12a\*\`-\`f12f\*\`)

### <a name="val-f12aa"></a>`f12aa`

```sml
val f12aa : eigsh_options
```

Default options for symmetric/Hermitian sparse eigensolvers ([`f12aa`](#val-f12aa)).

### <a name="val-nag_sparse_sym_eig_opts"></a>`nag_sparse_sym_eig_opts`

```sml
val nag_sparse_sym_eig_opts : eigsh_options
```

Default symmetric/Hermitian sparse eigensolver options ([`f12aa`](#val-f12aa)).

### <a name="val-f12ab"></a>`f12ab`

```sml
val f12ab : eigsh_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigsh_result
```

`f12ab opts {a, b}` computes `k` eigenpairs of symmetric/Hermitian `A x = lambda B x`.

**Equivalents** NAG [`f12ab`](#val-f12ab) ([`nag_sparse_sym_eig_solve`](#val-nag_sparse_sym_eig_solve)); [`SparseEigen.eigsh`](../../../sparse/sig/SPARSE_EIGEN.md#val-eigsh).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f12ab.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-f12ab.b"></a>`b` | `'a SparseMat.t option` |  |

### <a name="val-nag_sparse_sym_eig_solve"></a>`nag_sparse_sym_eig_solve`

```sml
val nag_sparse_sym_eig_solve : eigsh_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigsh_result
```

`nag_sparse_sym_eig_solve opts args` solves symmetric sparse eigenproblem ([`f12ab`](#val-f12ab)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sparse_sym_eig_solve.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-nag_sparse_sym_eig_solve.b"></a>`b` | `'a SparseMat.t option` |  |

### <a name="val-f12ac"></a>`f12ac`

```sml
val f12ac : arnoldi_options -> 'a TensorDtype.dtype -> 'a arnoldi_action
```

`f12ac opts dt` starts pure reverse-communication symmetric Lanczos/Arnoldi ([`f12ac`](#val-f12ac)).

**Equivalents** NAG [`f12ac`](#val-f12ac) ([`nag_sparse_sym_arnoldi_init`](#val-nag_sparse_sym_arnoldi_init)); [`SparseEigen.arnoldiInit`](../../../sparse/sig/SPARSE_EIGEN.md#val-arnoldiinit).

### <a name="val-nag_sparse_sym_arnoldi_init"></a>`nag_sparse_sym_arnoldi_init`

```sml
val nag_sparse_sym_arnoldi_init : arnoldi_options -> 'a TensorDtype.dtype -> 'a arnoldi_action
```

`nag_sparse_sym_arnoldi_init opts dt` initializes symmetric reverse-comm Arnoldi ([`f12ac`](#val-f12ac)).

### <a name="val-f12ad"></a>`f12ad`

```sml
val f12ad : 'a arnoldi_state -> 'a arnoldi_response -> 'a arnoldi_action
```

`f12ad st resp` advances pure reverse-communication symmetric Lanczos/Arnoldi state.

**Equivalents** NAG [`f12ad`](#val-f12ad) ([`nag_sparse_sym_arnoldi_step`](#val-nag_sparse_sym_arnoldi_step)); [`SparseEigen.arnoldiStep`](../../../sparse/sig/SPARSE_EIGEN.md#val-arnoldistep).

### <a name="val-nag_sparse_sym_arnoldi_step"></a>`nag_sparse_sym_arnoldi_step`

```sml
val nag_sparse_sym_arnoldi_step : 'a arnoldi_state -> 'a arnoldi_response -> 'a arnoldi_action
```

`nag_sparse_sym_arnoldi_step st resp` advances symmetric reverse-comm Arnoldi ([`f12ad`](#val-f12ad)).

### <a name="val-f12fa"></a>`f12fa`

```sml
val f12fa : eigs_options
```

Default options for general non-symmetric sparse eigensolvers ([`f12fa`](#val-f12fa)).

### <a name="val-nag_sparse_gen_eig_opts"></a>`nag_sparse_gen_eig_opts`

```sml
val nag_sparse_gen_eig_opts : eigs_options
```

Default general sparse eigensolver options ([`f12fa`](#val-f12fa)).

### <a name="val-f12fb"></a>`f12fb`

```sml
val f12fb : eigs_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigs_result
```

`f12fb opts {a, b}` computes `k` eigenpairs of general sparse `A x = lambda B x`.

**Equivalents** NAG [`f12fb`](#val-f12fb) ([`nag_sparse_gen_eig_solve`](#val-nag_sparse_gen_eig_solve)); [`SparseEigen.eigs`](../../../sparse/sig/SPARSE_EIGEN.md#val-eigs).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f12fb.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-f12fb.b"></a>`b` | `'a SparseMat.t option` |  |

### <a name="val-nag_sparse_gen_eig_solve"></a>`nag_sparse_gen_eig_solve`

```sml
val nag_sparse_gen_eig_solve : eigs_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigs_result
```

`nag_sparse_gen_eig_solve opts args` solves general sparse eigenproblem ([`f12fb`](#val-f12fb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sparse_gen_eig_solve.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-nag_sparse_gen_eig_solve.b"></a>`b` | `'a SparseMat.t option` |  |

### <a name="val-f12fc"></a>`f12fc`

```sml
val f12fc : arnoldi_options -> 'a TensorDtype.dtype -> 'a arnoldi_action
```

`f12fc opts dt` starts pure reverse-communication general Krylov-Schur / Arnoldi.

**Equivalents** NAG [`f12fc`](#val-f12fc) ([`nag_sparse_gen_arnoldi_init`](#val-nag_sparse_gen_arnoldi_init)); [`SparseEigen.arnoldiInit`](../../../sparse/sig/SPARSE_EIGEN.md#val-arnoldiinit).

### <a name="val-nag_sparse_gen_arnoldi_init"></a>`nag_sparse_gen_arnoldi_init`

```sml
val nag_sparse_gen_arnoldi_init : arnoldi_options -> 'a TensorDtype.dtype -> 'a arnoldi_action
```

`nag_sparse_gen_arnoldi_init opts dt` starts general reverse-comm Arnoldi ([`f12fc`](#val-f12fc)).

### <a name="val-f12fd"></a>`f12fd`

```sml
val f12fd : 'a arnoldi_state -> 'a arnoldi_response -> 'a arnoldi_action
```

`f12fd st resp` advances pure reverse-communication general Arnoldi state.

**Equivalents** NAG [`f12fd`](#val-f12fd) ([`nag_sparse_gen_arnoldi_step`](#val-nag_sparse_gen_arnoldi_step)); [`SparseEigen.arnoldiStep`](../../../sparse/sig/SPARSE_EIGEN.md#val-arnoldistep).

### <a name="val-nag_sparse_gen_arnoldi_step"></a>`nag_sparse_gen_arnoldi_step`

```sml
val nag_sparse_gen_arnoldi_step : 'a arnoldi_state -> 'a arnoldi_response -> 'a arnoldi_action
```

`nag_sparse_gen_arnoldi_step st resp` advances general reverse-comm Arnoldi ([`f12fd`](#val-f12fd)).

### <a name="val-f12fe"></a>`f12fe`

```sml
val f12fe : svds_options -> 'a SparseMat.t -> 'a svds_result
```

`f12fe opts a` computes `k` singular triplets of sparse matrix `a`.

**Equivalents** NAG [`f12fe`](#val-f12fe) ([`nag_sparse_svd`](#val-nag_sparse_svd)); [`SparseEigen.svds`](../../../sparse/sig/SPARSE_EIGEN.md#val-svds).

### <a name="val-nag_sparse_svd"></a>`nag_sparse_svd`

```sml
val nag_sparse_svd : svds_options -> 'a SparseMat.t -> 'a svds_result
```

`nag_sparse_svd opts a` computes sparse SVD ([`f12fe`](#val-f12fe)).

## FEAST Contour-Integration Subspace Eigensolver (\`f12j\*\`)

### <a name="val-f12ja"></a>`f12ja`

```sml
val f12ja : feast_options
```

Default FEAST contour-integration options ([`f12ja`](#val-f12ja)).

### <a name="val-nag_feast_default_opts"></a>`nag_feast_default_opts`

```sml
val nag_feast_default_opts : feast_options
```

Default FEAST options ([`f12ja`](#val-f12ja)).

### <a name="val-f12jb"></a>`f12jb`

```sml
val f12jb : feast_options -> {a : 'a SparseMat.t, emin : real, emax : real} -> 'a feast_hermitian_result
```

`f12jb opts {a, emin, emax}` computes all eigenvalues of Hermitian `a` in `[emin, emax]` via FEAST.

**Equivalents** NAG [`f12jb`](#val-f12jb) ([`nag_feast_hermitian`](#val-nag_feast_hermitian)); [`SparseEigen.feastHermitian`](../../../sparse/sig/SPARSE_EIGEN.md#val-feasthermitian).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f12jb.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-f12jb.emin"></a>`emin` | `real` |  |
| <a name="fld-f12jb.emax"></a>`emax` | `real` |  |

### <a name="val-nag_feast_hermitian"></a>`nag_feast_hermitian`

```sml
val nag_feast_hermitian : feast_options -> {a : 'a SparseMat.t, emin : real, emax : real} -> 'a feast_hermitian_result
```

`nag_feast_hermitian opts args` solves standard Hermitian FEAST ([`f12jb`](#val-f12jb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_feast_hermitian.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-nag_feast_hermitian.emin"></a>`emin` | `real` |  |
| <a name="fld-nag_feast_hermitian.emax"></a>`emax` | `real` |  |

### <a name="val-f12jc"></a>`f12jc`

```sml
val f12jc : feast_options -> {n : int, hermitian : bool, generalized : bool, contour : feast_contour} -> feast_action
```

`f12jc opts spec` starts pure reverse-communication FEAST contour eigensolver.

**Equivalents** NAG [`f12jc`](#val-f12jc) ([`nag_feast_rev_init`](#val-nag_feast_rev_init)); [`SparseEigen.feastInit`](../../../sparse/sig/SPARSE_EIGEN.md#val-feastinit).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f12jc.n"></a>`n` | `int` |  |
| <a name="fld-f12jc.hermitian"></a>`hermitian` | `bool` |  |
| <a name="fld-f12jc.generalized"></a>`generalized` | `bool` |  |
| <a name="fld-f12jc.contour"></a>`contour` | `feast_contour` |  |

### <a name="val-nag_feast_rev_init"></a>`nag_feast_rev_init`

```sml
val nag_feast_rev_init : feast_options -> {n : int, hermitian : bool, generalized : bool, contour : feast_contour} -> feast_action
```

`nag_feast_rev_init opts spec` initializes reverse-comm FEAST ([`f12jc`](#val-f12jc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_feast_rev_init.n"></a>`n` | `int` |  |
| <a name="fld-nag_feast_rev_init.hermitian"></a>`hermitian` | `bool` |  |
| <a name="fld-nag_feast_rev_init.generalized"></a>`generalized` | `bool` |  |
| <a name="fld-nag_feast_rev_init.contour"></a>`contour` | `feast_contour` |  |

### <a name="val-f12jd"></a>`f12jd`

```sml
val f12jd : feast_state -> feast_response -> feast_action
```

`f12jd st resp` advances pure reverse-communication FEAST state `st`.

**Equivalents** NAG [`f12jd`](#val-f12jd) ([`nag_feast_rev_step`](#val-nag_feast_rev_step)); [`SparseEigen.feastStep`](../../../sparse/sig/SPARSE_EIGEN.md#val-feaststep).

### <a name="val-nag_feast_rev_step"></a>`nag_feast_rev_step`

```sml
val nag_feast_rev_step : feast_state -> feast_response -> feast_action
```

`nag_feast_rev_step st resp` advances reverse-comm FEAST ([`f12jd`](#val-f12jd)).

### <a name="val-f12je"></a>`f12je`

```sml
val f12je : feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, emin : real, emax : real} -> 'a feast_hermitian_result
```

`f12je opts {a, b, emin, emax}` computes all eigenvalues of Hermitian pencil `(a, b)` in `[emin, emax]` via FEAST.

**Equivalents** NAG [`f12je`](#val-f12je) ([`nag_feast_gen_hermitian`](#val-nag_feast_gen_hermitian)); [`SparseEigen.feastGenHermitian`](../../../sparse/sig/SPARSE_EIGEN.md#val-feastgenhermitian).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f12je.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-f12je.b"></a>`b` | `'a SparseMat.t` |  |
| <a name="fld-f12je.emin"></a>`emin` | `real` |  |
| <a name="fld-f12je.emax"></a>`emax` | `real` |  |

### <a name="val-nag_feast_gen_hermitian"></a>`nag_feast_gen_hermitian`

```sml
val nag_feast_gen_hermitian : feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, emin : real, emax : real} -> 'a feast_hermitian_result
```

`nag_feast_gen_hermitian opts args` solves generalized Hermitian FEAST ([`f12je`](#val-f12je)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_feast_gen_hermitian.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-nag_feast_gen_hermitian.b"></a>`b` | `'a SparseMat.t` |  |
| <a name="fld-nag_feast_gen_hermitian.emin"></a>`emin` | `real` |  |
| <a name="fld-nag_feast_gen_hermitian.emax"></a>`emax` | `real` |  |

### <a name="val-f12jf"></a>`f12jf`

```sml
val f12jf : feast_options -> {a : 'a SparseMat.t, contour : feast_contour} -> feast_general_result
```

`f12jf opts {a, contour}` computes all eigenvalues of general sparse `a` inside `contour` via FEAST.

**Equivalents** NAG [`f12jf`](#val-f12jf) ([`nag_feast_general`](#val-nag_feast_general)); [`SparseEigen.feastGeneral`](../../../sparse/sig/SPARSE_EIGEN.md#val-feastgeneral).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f12jf.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-f12jf.contour"></a>`contour` | `feast_contour` |  |

### <a name="val-nag_feast_general"></a>`nag_feast_general`

```sml
val nag_feast_general : feast_options -> {a : 'a SparseMat.t, contour : feast_contour} -> feast_general_result
```

`nag_feast_general opts args` solves general non-Hermitian FEAST ([`f12jf`](#val-f12jf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_feast_general.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-nag_feast_general.contour"></a>`contour` | `feast_contour` |  |

### <a name="val-f12jg"></a>`f12jg`

```sml
val f12jg : feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, contour : feast_contour} -> feast_general_result
```

`f12jg opts {a, b, contour}` computes all eigenvalues of general pencil `(a, b)` inside `contour` via FEAST.

**Equivalents** NAG [`f12jg`](#val-f12jg) ([`nag_feast_gen_general`](#val-nag_feast_gen_general)); [`SparseEigen.feastGenGeneral`](../../../sparse/sig/SPARSE_EIGEN.md#val-feastgengeneral).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f12jg.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-f12jg.b"></a>`b` | `'a SparseMat.t` |  |
| <a name="fld-f12jg.contour"></a>`contour` | `feast_contour` |  |

### <a name="val-nag_feast_gen_general"></a>`nag_feast_gen_general`

```sml
val nag_feast_gen_general : feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, contour : feast_contour} -> feast_general_result
```

`nag_feast_gen_general opts args` solves generalized non-Hermitian FEAST ([`f12jg`](#val-f12jg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_feast_gen_general.a"></a>`a` | `'a SparseMat.t` |  |
| <a name="fld-nag_feast_gen_general.b"></a>`b` | `'a SparseMat.t` |  |
| <a name="fld-nag_feast_gen_general.contour"></a>`contour` | `feast_contour` |  |

## Sparse Quadratic &amp; Polynomial Eigenproblems (\`f12k\*\`)

### <a name="val-f12ka"></a>`f12ka`

```sml
val f12ka : pep_options -> {m : 'a SparseMat.t, c : 'a SparseMat.t, k : 'a SparseMat.t} -> pep_result
```

`f12ka opts {m, c, k}` solves sparse quadratic eigenproblem `(lambda^2 M + lambda C + K) x = 0`.

**Equivalents** [`SparseEigen.sparseQep`](../../../sparse/sig/SPARSE_EIGEN.md#val-sparseqep).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f12ka.m"></a>`m` | `'a SparseMat.t` |  |
| <a name="fld-f12ka.c"></a>`c` | `'a SparseMat.t` |  |
| <a name="fld-f12ka.k"></a>`k` | `'a SparseMat.t` |  |

### <a name="val-nag_sparse_qep"></a>`nag_sparse_qep`

```sml
val nag_sparse_qep : pep_options -> {m : 'a SparseMat.t, c : 'a SparseMat.t, k : 'a SparseMat.t} -> pep_result
```

`nag_sparse_qep opts args` solves sparse QEP ([`f12ka`](#val-f12ka)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sparse_qep.m"></a>`m` | `'a SparseMat.t` |  |
| <a name="fld-nag_sparse_qep.c"></a>`c` | `'a SparseMat.t` |  |
| <a name="fld-nag_sparse_qep.k"></a>`k` | `'a SparseMat.t` |  |

### <a name="val-f12kb"></a>`f12kb`

```sml
val f12kb : pep_options -> 'a SparseMat.t list -> pep_result
```

`f12kb opts coeffs` solves sparse polynomial eigenproblem `(sum_j lambda^j A_j) x = 0`.

**Equivalents** [`SparseEigen.sparsePep`](../../../sparse/sig/SPARSE_EIGEN.md#val-sparsepep).

### <a name="val-nag_sparse_pep"></a>`nag_sparse_pep`

```sml
val nag_sparse_pep : pep_options -> 'a SparseMat.t list -> pep_result
```

`nag_sparse_pep opts coeffs` solves sparse PEP ([`f12kb`](#val-f12kb)).

---

<sub>Generated by runedoc from lib/compat/nag/sparsefft/nag\_f12\_sig.sml; do not edit.</sub>
