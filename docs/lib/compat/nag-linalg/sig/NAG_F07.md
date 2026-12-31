# signature NAG_F07

[NAG Compatibility: Dense Linear Algebra &amp; Randomized NLA](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_F07**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 54 of 54 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/linalg/nag\_f07\_sig.sml](../../../../../lib/compat/nag/linalg/nag_f07_sig.sml) |

## Synopsis

```sml
signature NAG_F07
structure NagF07 :> NAG_F07
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagF07`](../str/NagF07.md) | NAG Mark 31.1 Chapter F07 compatibility facade. | [lib/compat/nag/linalg/nag\_f07.sml](../../../../../lib/compat/nag/linalg/nag_f07.sml) |

NAG Mark 31.1 Chapter `F07` LAPACK linear equations compatibility facade.

**Equivalents** NAG Mark 31.1 `F07` ([`f07aa`](#val-f07aa)\-[`f07te`](#val-f07te), banded [`f07hd`](#val-f07hd)/[`f07he`](#val-f07he),
packed [`f07gd`](#val-f07gd)\-[`f07qe`](#val-f07qe), equilibration [`f07aq`](#val-f07aq)/[`f07fq`](#val-f07fq), condition [`f07ag`](#val-f07ag)/
[`f07fg`](#val-f07fg), expert [`f07ab`](#val-f07ab)/[`f07fb`](#val-f07fb)/[`f07mb`](#val-f07mb), Cholesky rank-1 updates); [`Lapack`](../../../tensor/str/Lapack.md).

## Interface

<pre>
signature NAG_F07 =
sig
  type <a href="#type-uplo">uplo</a> = Lapack.uplo
  type <a href="#type-matrix_norm">matrix_norm</a> = Lapack.matrix_norm
  type 'a <a href="#type-sym_banded">sym_banded</a> = 'a Blas.sym_banded
  type 'a <a href="#type-packed">packed</a> = 'a Blas.packed
  type 'a <a href="#type-packed_ldlt">packed_ldlt</a> = 'a Lapack.packed_ldlt
  type 'a <a href="#type-expert_solve_result">expert_solve_result</a> = 'a Lapack.expert_solve_result
  val <a href="#val-f07ad">f07ad</a> : 'a Tensor.t -&gt; {<a href="#fld-f07ad.p">p</a> : Tensor.i64, <a href="#fld-f07ad.l">l</a> : 'a Tensor.t, <a href="#fld-f07ad.u">u</a> : 'a Tensor.t}
  val <a href="#val-nag_dgetrf">nag_dgetrf</a> : 'a Tensor.t -&gt; {<a href="#fld-nag_dgetrf.p">p</a> : Tensor.i64, <a href="#fld-nag_dgetrf.l">l</a> : 'a Tensor.t, <a href="#fld-nag_dgetrf.u">u</a> : 'a Tensor.t}
  val <a href="#val-f07aa">f07aa</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dgesv">nag_dgesv</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f07ab">f07ab</a> : {<a href="#fld-f07ab.equilibrate">equilibrate</a> : bool} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-nag_dgesvx">nag_dgesvx</a> : {<a href="#fld-nag_dgesvx.equilibrate">equilibrate</a> : bool} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-f07ag">f07ag</a> : {<a href="#fld-f07ag.norm">norm</a> : matrix_norm} -&gt; 'a Tensor.t -&gt; real
  val <a href="#val-nag_dgecon">nag_dgecon</a> : {<a href="#fld-nag_dgecon.norm">norm</a> : matrix_norm} -&gt; 'a Tensor.t -&gt; real
  val <a href="#val-f07aq">f07aq</a> : 'a Tensor.t -&gt; {<a href="#fld-f07aq.r">r</a> : Tensor.f64, <a href="#fld-f07aq.c">c</a> : Tensor.f64, <a href="#fld-f07aq.rowcnd">rowcnd</a> : real, <a href="#fld-f07aq.colcnd">colcnd</a> : real, <a href="#fld-f07aq.amax">amax</a> : real}
  val <a href="#val-nag_dgeequ">nag_dgeequ</a> : 'a Tensor.t -&gt; {<a href="#fld-nag_dgeequ.r">r</a> : Tensor.f64, <a href="#fld-nag_dgeequ.c">c</a> : Tensor.f64, <a href="#fld-nag_dgeequ.rowcnd">rowcnd</a> : real, <a href="#fld-nag_dgeequ.colcnd">colcnd</a> : real, <a href="#fld-nag_dgeequ.amax">amax</a> : real}
  val <a href="#val-f07fd">f07fd</a> : {<a href="#fld-f07fd.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dpotrf">nag_dpotrf</a> : {<a href="#fld-nag_dpotrf.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f07fe">f07fe</a> : {<a href="#fld-f07fe.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dpotrs">nag_dpotrs</a> : {<a href="#fld-nag_dpotrs.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f07fj">f07fj</a> : {<a href="#fld-f07fj.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dpotri">nag_dpotri</a> : {<a href="#fld-nag_dpotri.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f07fb">f07fb</a> : {<a href="#fld-f07fb.uplo">uplo</a> : uplo, <a href="#fld-f07fb.equilibrate">equilibrate</a> : bool} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-nag_dposvx">nag_dposvx</a> : {<a href="#fld-nag_dposvx.uplo">uplo</a> : uplo, <a href="#fld-nag_dposvx.equilibrate">equilibrate</a> : bool} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-f07fg">f07fg</a> : {<a href="#fld-f07fg.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; real
  val <a href="#val-nag_dpocon">nag_dpocon</a> : {<a href="#fld-nag_dpocon.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; real
  val <a href="#val-f07fq">f07fq</a> : 'a Tensor.t -&gt; {<a href="#fld-f07fq.s">s</a> : Tensor.f64, <a href="#fld-f07fq.scond">scond</a> : real, <a href="#fld-f07fq.amax">amax</a> : real}
  val <a href="#val-nag_dpoequ">nag_dpoequ</a> : 'a Tensor.t -&gt; {<a href="#fld-nag_dpoequ.s">s</a> : Tensor.f64, <a href="#fld-nag_dpoequ.scond">scond</a> : real, <a href="#fld-nag_dpoequ.amax">amax</a> : real}
  val <a href="#val-f07gd">f07gd</a> : 'a packed -&gt; 'a packed
  val <a href="#val-nag_dpptrf">nag_dpptrf</a> : 'a packed -&gt; 'a packed
  val <a href="#val-f07ge">f07ge</a> : 'a packed * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dpptrs">nag_dpptrs</a> : 'a packed * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f07hd">f07hd</a> : 'a sym_banded -&gt; 'a sym_banded
  val <a href="#val-nag_dpbtrf">nag_dpbtrf</a> : 'a sym_banded -&gt; 'a sym_banded
  val <a href="#val-f07he">f07he</a> : 'a sym_banded * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dpbtrs">nag_dpbtrs</a> : 'a sym_banded * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f07md">f07md</a> : {<a href="#fld-f07md.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; {l : 'a Tensor.t, d : 'a Tensor.t, perm : Tensor.i64}
  val <a href="#val-nag_dsytrf">nag_dsytrf</a> : {<a href="#fld-nag_dsytrf.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; {l : 'a Tensor.t, d : 'a Tensor.t, perm : Tensor.i64}
  val <a href="#val-f07mb">f07mb</a> : {<a href="#fld-f07mb.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-nag_dsysvx">nag_dsysvx</a> : {<a href="#fld-nag_dsysvx.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-f07pd">f07pd</a> : 'a packed -&gt; 'a packed_ldlt
  val <a href="#val-nag_dsptrf">nag_dsptrf</a> : 'a packed -&gt; 'a packed_ldlt
  val <a href="#val-f07pe">f07pe</a> : 'a packed_ldlt * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dsptrs">nag_dsptrs</a> : 'a packed_ldlt * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f07qd">f07qd</a> : 'a packed -&gt; 'a packed_ldlt
  val <a href="#val-nag_zhptrf">nag_zhptrf</a> : 'a packed -&gt; 'a packed_ldlt
  val <a href="#val-f07qe">f07qe</a> : 'a packed_ldlt * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_zhptrs">nag_zhptrs</a> : 'a packed_ldlt * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f07te">f07te</a> : {<a href="#fld-f07te.uplo">uplo</a> : uplo, <a href="#fld-f07te.trans">trans</a> : Blas.trans, <a href="#fld-f07te.unitdiag">unitDiag</a> : bool} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_dtrtrs">nag_dtrtrs</a> : {<a href="#fld-nag_dtrtrs.uplo">uplo</a> : uplo, <a href="#fld-nag_dtrtrs.trans">trans</a> : Blas.trans, <a href="#fld-nag_dtrtrs.unitdiag">unitDiag</a> : bool} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f07cu">f07cu</a> : {<a href="#fld-f07cu.uplo">uplo</a> : uplo} -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_chol_update">nag_chol_update</a> : {<a href="#fld-nag_chol_update.uplo">uplo</a> : uplo} -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-f07cd">f07cd</a> : {<a href="#fld-f07cd.uplo">uplo</a> : uplo} -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_chol_downdate">nag_chol_downdate</a> : {<a href="#fld-nag_chol_downdate.uplo">uplo</a> : uplo} -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
end
</pre>

### <a name="type-uplo"></a>`uplo`

```sml
type uplo = Lapack.uplo
```

Triangle selector ([`Lapack.uplo`](../../../tensor/sig/LAPACK.md#type-uplo)).

### <a name="type-matrix_norm"></a>`matrix_norm`

```sml
type matrix_norm = Lapack.matrix_norm
```

Matrix norm selector ([`Lapack.matrix_norm`](../../../tensor/sig/LAPACK.md#type-matrix_norm)).

### <a name="type-sym_banded"></a>`sym_banded`

```sml
type 'a sym_banded = 'a Blas.sym_banded
```

Symmetric/Hermitian banded matrix ([`Blas.sym_banded`](../../../tensor/sig/BLAS.md#type-sym_banded)).

### <a name="type-packed"></a>`packed`

```sml
type 'a packed = 'a Blas.packed
```

Packed triangular/symmetric/Hermitian matrix ([`Blas.packed`](../../../tensor/sig/BLAS.md#type-packed)).

### <a name="type-packed_ldlt"></a>`packed_ldlt`

```sml
type 'a packed_ldlt = 'a Lapack.packed_ldlt
```

Packed Bunch-Kaufman factorization ([`Lapack.packed_ldlt`](../../../tensor/sig/LAPACK.md#type-packed_ldlt)).

### <a name="type-expert_solve_result"></a>`expert_solve_result`

```sml
type 'a expert_solve_result = 'a Lapack.expert_solve_result
```

Expert solver result ([`Lapack.expert_solve_result`](../../../tensor/sig/LAPACK.md#type-expert_solve_result)).

### <a name="val-f07ad"></a>`f07ad`

```sml
val f07ad : 'a Tensor.t -> {p : Tensor.i64, l : 'a Tensor.t, u : 'a Tensor.t}
```

`f07ad a` computes partial-pivoted LU factorization `A[..., p, :] = L @ U`.

**Equivalents** NAG [`f07ad`](#val-f07ad) ([`nag_dgetrf`](#val-nag_dgetrf)); [`Lapack.lu`](../../../tensor/sig/LAPACK.md#val-lu).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07ad.p"></a>`p` | `Tensor.i64` |  |
| <a name="fld-f07ad.l"></a>`l` | `'a Tensor.t` |  |
| <a name="fld-f07ad.u"></a>`u` | `'a Tensor.t` |  |

### <a name="val-nag_dgetrf"></a>`nag_dgetrf`

```sml
val nag_dgetrf : 'a Tensor.t -> {p : Tensor.i64, l : 'a Tensor.t, u : 'a Tensor.t}
```

`nag_dgetrf a` computes LU factorization ([`f07ad`](#val-f07ad)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgetrf.p"></a>`p` | `Tensor.i64` |  |
| <a name="fld-nag_dgetrf.l"></a>`l` | `'a Tensor.t` |  |
| <a name="fld-nag_dgetrf.u"></a>`u` | `'a Tensor.t` |  |

### <a name="val-f07aa"></a>`f07aa`

```sml
val f07aa : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`f07aa (a, b)` solves linear system `A X = B`.

**Equivalents** NAG [`f07aa`](#val-f07aa) ([`nag_dgesv`](#val-nag_dgesv)); [`Lapack.solve`](../../../tensor/sig/LAPACK.md#val-solve).

### <a name="val-nag_dgesv"></a>`nag_dgesv`

```sml
val nag_dgesv : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_dgesv (a, b)` solves `A X = B` ([`f07aa`](#val-f07aa)).

### <a name="val-f07ab"></a>`f07ab`

```sml
val f07ab : {equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`f07ab {equilibrate} (a, b)` solves `A X = B` via expert driver with iterative refinement.

**Equivalents** NAG [`f07ab`](#val-f07ab) ([`nag_dgesvx`](#val-nag_dgesvx)); [`Lapack.gesvx`](../../../tensor/sig/LAPACK.md#val-gesvx).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07ab.equilibrate"></a>`equilibrate` | `bool` |  |

### <a name="val-nag_dgesvx"></a>`nag_dgesvx`

```sml
val nag_dgesvx : {equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`nag_dgesvx {equilibrate} (a, b)` solves `A X = B` via `gesvx` ([`f07ab`](#val-f07ab)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgesvx.equilibrate"></a>`equilibrate` | `bool` |  |

### <a name="val-f07ag"></a>`f07ag`

```sml
val f07ag : {norm : matrix_norm} -> 'a Tensor.t -> real
```

`f07ag {norm} a` estimates reciprocal 1-norm or inf-norm condition number.

**Equivalents** NAG [`f07ag`](#val-f07ag) ([`nag_dgecon`](#val-nag_dgecon)); [`Lapack.gecon`](../../../tensor/sig/LAPACK.md#val-gecon).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07ag.norm"></a>`norm` | `matrix_norm` |  |

### <a name="val-nag_dgecon"></a>`nag_dgecon`

```sml
val nag_dgecon : {norm : matrix_norm} -> 'a Tensor.t -> real
```

`nag_dgecon {norm} a` estimates reciprocal condition number ([`f07ag`](#val-f07ag)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgecon.norm"></a>`norm` | `matrix_norm` |  |

### <a name="val-f07aq"></a>`f07aq`

```sml
val f07aq : 'a Tensor.t -> {r : Tensor.f64, c : Tensor.f64, rowcnd : real, colcnd : real, amax : real}
```

`f07aq a` computes row and column equilibration scale factors.

**Equivalents** NAG [`f07aq`](#val-f07aq) ([`nag_dgeequ`](#val-nag_dgeequ)); [`Lapack.geequ`](../../../tensor/sig/LAPACK.md#val-geequ).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07aq.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-f07aq.c"></a>`c` | `Tensor.f64` |  |
| <a name="fld-f07aq.rowcnd"></a>`rowcnd` | `real` |  |
| <a name="fld-f07aq.colcnd"></a>`colcnd` | `real` |  |
| <a name="fld-f07aq.amax"></a>`amax` | `real` |  |

### <a name="val-nag_dgeequ"></a>`nag_dgeequ`

```sml
val nag_dgeequ : 'a Tensor.t -> {r : Tensor.f64, c : Tensor.f64, rowcnd : real, colcnd : real, amax : real}
```

`nag_dgeequ a` computes row and column equilibration factors ([`f07aq`](#val-f07aq)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgeequ.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-nag_dgeequ.c"></a>`c` | `Tensor.f64` |  |
| <a name="fld-nag_dgeequ.rowcnd"></a>`rowcnd` | `real` |  |
| <a name="fld-nag_dgeequ.colcnd"></a>`colcnd` | `real` |  |
| <a name="fld-nag_dgeequ.amax"></a>`amax` | `real` |  |

### <a name="val-f07fd"></a>`f07fd`

```sml
val f07fd : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t
```

`f07fd {uplo} a` computes the dense Cholesky factor of SPD/HPD `a`.

**Equivalents** NAG [`f07fd`](#val-f07fd) ([`nag_dpotrf`](#val-nag_dpotrf)); [`Lapack.cholesky`](../../../tensor/sig/LAPACK.md#val-cholesky).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07fd.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_dpotrf"></a>`nag_dpotrf`

```sml
val nag_dpotrf : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t
```

`nag_dpotrf {uplo} a` computes dense Cholesky factor ([`f07fd`](#val-f07fd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dpotrf.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-f07fe"></a>`f07fe`

```sml
val f07fe : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`f07fe {uplo} (fac, b)` solves `A X = B` given dense Cholesky factor `fac`.

**Equivalents** NAG [`f07fe`](#val-f07fe) ([`nag_dpotrs`](#val-nag_dpotrs)); [`Lapack.choleskySolve`](../../../tensor/sig/LAPACK.md#val-choleskysolve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07fe.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_dpotrs"></a>`nag_dpotrs`

```sml
val nag_dpotrs : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_dpotrs {uplo} (fac, b)` solves given Cholesky factor ([`f07fe`](#val-f07fe)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dpotrs.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-f07fj"></a>`f07fj`

```sml
val f07fj : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t
```

`f07fj {uplo} fac` computes `A^-1` given dense Cholesky factor `fac`.

**Equivalents** NAG [`f07fj`](#val-f07fj) ([`nag_dpotri`](#val-nag_dpotri)); [`Lapack.choleskyInv`](../../../tensor/sig/LAPACK.md#val-choleskyinv).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07fj.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_dpotri"></a>`nag_dpotri`

```sml
val nag_dpotri : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t
```

`nag_dpotri {uplo} fac` computes `A^-1` from Cholesky factor ([`f07fj`](#val-f07fj)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dpotri.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-f07fb"></a>`f07fb`

```sml
val f07fb : {uplo : uplo, equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`f07fb {uplo, equilibrate} (a, b)` solves SPD/HPD `A X = B` via expert Cholesky driver.

**Equivalents** NAG [`f07fb`](#val-f07fb) ([`nag_dposvx`](#val-nag_dposvx)); [`Lapack.posvx`](../../../tensor/sig/LAPACK.md#val-posvx).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07fb.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-f07fb.equilibrate"></a>`equilibrate` | `bool` |  |

### <a name="val-nag_dposvx"></a>`nag_dposvx`

```sml
val nag_dposvx : {uplo : uplo, equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`nag_dposvx opts (a, b)` solves SPD/HPD `A X = B` via `posvx` ([`f07fb`](#val-f07fb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dposvx.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-nag_dposvx.equilibrate"></a>`equilibrate` | `bool` |  |

### <a name="val-f07fg"></a>`f07fg`

```sml
val f07fg : {uplo : uplo} -> 'a Tensor.t -> real
```

`f07fg {uplo} a` estimates reciprocal 1-norm condition number of SPD/HPD `a`.

**Equivalents** NAG [`f07fg`](#val-f07fg) ([`nag_dpocon`](#val-nag_dpocon)); [`Lapack.pocon`](../../../tensor/sig/LAPACK.md#val-pocon).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07fg.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_dpocon"></a>`nag_dpocon`

```sml
val nag_dpocon : {uplo : uplo} -> 'a Tensor.t -> real
```

`nag_dpocon {uplo} a` estimates SPD reciprocal condition number ([`f07fg`](#val-f07fg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dpocon.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-f07fq"></a>`f07fq`

```sml
val f07fq : 'a Tensor.t -> {s : Tensor.f64, scond : real, amax : real}
```

`f07fq a` computes diagonal equilibration scale factors for SPD/HPD `a`.

**Equivalents** NAG [`f07fq`](#val-f07fq) ([`nag_dpoequ`](#val-nag_dpoequ)); [`Lapack.poequ`](../../../tensor/sig/LAPACK.md#val-poequ).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07fq.s"></a>`s` | `Tensor.f64` |  |
| <a name="fld-f07fq.scond"></a>`scond` | `real` |  |
| <a name="fld-f07fq.amax"></a>`amax` | `real` |  |

### <a name="val-nag_dpoequ"></a>`nag_dpoequ`

```sml
val nag_dpoequ : 'a Tensor.t -> {s : Tensor.f64, scond : real, amax : real}
```

`nag_dpoequ a` computes SPD diagonal equilibration factors ([`f07fq`](#val-f07fq)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dpoequ.s"></a>`s` | `Tensor.f64` |  |
| <a name="fld-nag_dpoequ.scond"></a>`scond` | `real` |  |
| <a name="fld-nag_dpoequ.amax"></a>`amax` | `real` |  |

### <a name="val-f07gd"></a>`f07gd`

```sml
val f07gd : 'a packed -> 'a packed
```

`f07gd ap` computes the packed Cholesky factorization of SPD/HPD `ap`.

**Equivalents** NAG [`f07gd`](#val-f07gd) ([`nag_dpptrf`](#val-nag_dpptrf)); [`Lapack.pptrf`](../../../tensor/sig/LAPACK.md#val-pptrf).

### <a name="val-nag_dpptrf"></a>`nag_dpptrf`

```sml
val nag_dpptrf : 'a packed -> 'a packed
```

`nag_dpptrf ap` computes packed Cholesky factor ([`f07gd`](#val-f07gd)).

### <a name="val-f07ge"></a>`f07ge`

```sml
val f07ge : 'a packed * 'a Tensor.t -> 'a Tensor.t
```

`f07ge (fac, b)` solves `A X = B` given packed Cholesky factor `fac`.

**Equivalents** NAG [`f07ge`](#val-f07ge) ([`nag_dpptrs`](#val-nag_dpptrs)); [`Lapack.pptrs`](../../../tensor/sig/LAPACK.md#val-pptrs).

### <a name="val-nag_dpptrs"></a>`nag_dpptrs`

```sml
val nag_dpptrs : 'a packed * 'a Tensor.t -> 'a Tensor.t
```

`nag_dpptrs (fac, b)` solves given packed Cholesky factor ([`f07ge`](#val-f07ge)).

### <a name="val-f07hd"></a>`f07hd`

```sml
val f07hd : 'a sym_banded -> 'a sym_banded
```

`f07hd ab` computes the banded Cholesky factorization of SPD/HPD `ab`.

**Equivalents** NAG [`f07hd`](#val-f07hd) ([`nag_dpbtrf`](#val-nag_dpbtrf)); [`Lapack.pbtrf`](../../../tensor/sig/LAPACK.md#val-pbtrf).

### <a name="val-nag_dpbtrf"></a>`nag_dpbtrf`

```sml
val nag_dpbtrf : 'a sym_banded -> 'a sym_banded
```

`nag_dpbtrf ab` computes banded Cholesky factor ([`f07hd`](#val-f07hd)).

### <a name="val-f07he"></a>`f07he`

```sml
val f07he : 'a sym_banded * 'a Tensor.t -> 'a Tensor.t
```

`f07he (fac, b)` solves `A X = B` given banded Cholesky factor `fac`.

**Equivalents** NAG [`f07he`](#val-f07he) ([`nag_dpbtrs`](#val-nag_dpbtrs)); [`Lapack.pbtrs`](../../../tensor/sig/LAPACK.md#val-pbtrs).

### <a name="val-nag_dpbtrs"></a>`nag_dpbtrs`

```sml
val nag_dpbtrs : 'a sym_banded * 'a Tensor.t -> 'a Tensor.t
```

`nag_dpbtrs (fac, b)` solves given banded Cholesky factor ([`f07he`](#val-f07he)).

### <a name="val-f07md"></a>`f07md`

```sml
val f07md : {uplo : uplo} -> 'a Tensor.t -> {l : 'a Tensor.t, d : 'a Tensor.t, perm : Tensor.i64}
```

`f07md {uplo} a` computes dense Bunch-Kaufman factorization of symmetric/Hermitian `a`.

**Equivalents** NAG [`f07md`](#val-f07md) ([`nag_dsytrf`](#val-nag_dsytrf)); [`Lapack.ldlt`](../../../tensor/sig/LAPACK.md#val-ldlt).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07md.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_dsytrf"></a>`nag_dsytrf`

```sml
val nag_dsytrf : {uplo : uplo} -> 'a Tensor.t -> {l : 'a Tensor.t, d : 'a Tensor.t, perm : Tensor.i64}
```

`nag_dsytrf {uplo} a` computes dense Bunch-Kaufman factorization ([`f07md`](#val-f07md)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dsytrf.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-f07mb"></a>`f07mb`

```sml
val f07mb : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`f07mb {uplo} (a, b)` solves symmetric `A X = B` via expert Bunch-Kaufman driver.

**Equivalents** NAG [`f07mb`](#val-f07mb) ([`nag_dsysvx`](#val-nag_dsysvx)); [`Lapack.sysvx`](../../../tensor/sig/LAPACK.md#val-sysvx).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07mb.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_dsysvx"></a>`nag_dsysvx`

```sml
val nag_dsysvx : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`nag_dsysvx {uplo} (a, b)` solves symmetric `A X = B` via `sysvx` ([`f07mb`](#val-f07mb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dsysvx.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-f07pd"></a>`f07pd`

```sml
val f07pd : 'a packed -> 'a packed_ldlt
```

`f07pd ap` computes packed symmetric Bunch-Kaufman factorization.

**Equivalents** NAG [`f07pd`](#val-f07pd) ([`nag_dsptrf`](#val-nag_dsptrf)); [`Lapack.sptrf`](../../../tensor/sig/LAPACK.md#val-sptrf).

### <a name="val-nag_dsptrf"></a>`nag_dsptrf`

```sml
val nag_dsptrf : 'a packed -> 'a packed_ldlt
```

`nag_dsptrf ap` computes packed symmetric Bunch-Kaufman factor ([`f07pd`](#val-f07pd)).

### <a name="val-f07pe"></a>`f07pe`

```sml
val f07pe : 'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t
```

`f07pe (fac, b)` solves symmetric `A X = B` given packed factor `fac`.

**Equivalents** NAG [`f07pe`](#val-f07pe) ([`nag_dsptrs`](#val-nag_dsptrs)); [`Lapack.sptrs`](../../../tensor/sig/LAPACK.md#val-sptrs).

### <a name="val-nag_dsptrs"></a>`nag_dsptrs`

```sml
val nag_dsptrs : 'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t
```

`nag_dsptrs (fac, b)` solves packed symmetric system ([`f07pe`](#val-f07pe)).

### <a name="val-f07qd"></a>`f07qd`

```sml
val f07qd : 'a packed -> 'a packed_ldlt
```

`f07qd ap` computes packed Hermitian Bunch-Kaufman factorization.

**Equivalents** NAG [`f07qd`](#val-f07qd) ([`nag_zhptrf`](#val-nag_zhptrf)); [`Lapack.hptrf`](../../../tensor/sig/LAPACK.md#val-hptrf).

### <a name="val-nag_zhptrf"></a>`nag_zhptrf`

```sml
val nag_zhptrf : 'a packed -> 'a packed_ldlt
```

`nag_zhptrf ap` computes packed Hermitian Bunch-Kaufman factor ([`f07qd`](#val-f07qd)).

### <a name="val-f07qe"></a>`f07qe`

```sml
val f07qe : 'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t
```

`f07qe (fac, b)` solves Hermitian `A X = B` given packed factor `fac`.

**Equivalents** NAG [`f07qe`](#val-f07qe) ([`nag_zhptrs`](#val-nag_zhptrs)); [`Lapack.hptrs`](../../../tensor/sig/LAPACK.md#val-hptrs).

### <a name="val-nag_zhptrs"></a>`nag_zhptrs`

```sml
val nag_zhptrs : 'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t
```

`nag_zhptrs (fac, b)` solves packed Hermitian system ([`f07qe`](#val-f07qe)).

### <a name="val-f07te"></a>`f07te`

```sml
val f07te : {uplo : uplo, trans : Blas.trans, unitDiag : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`f07te opts (a, b)` solves triangular system `op(A) X = B`.

**Equivalents** NAG [`f07te`](#val-f07te) ([`nag_dtrtrs`](#val-nag_dtrtrs)); [`Lapack.solveTriangular`](../../../tensor/sig/LAPACK.md#val-solvetriangular).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07te.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-f07te.trans"></a>`trans` | `Blas.trans` |  |
| <a name="fld-f07te.unitdiag"></a>`unitDiag` | `bool` |  |

### <a name="val-nag_dtrtrs"></a>`nag_dtrtrs`

```sml
val nag_dtrtrs : {uplo : uplo, trans : Blas.trans, unitDiag : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_dtrtrs opts (a, b)` solves triangular system ([`f07te`](#val-f07te)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dtrtrs.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-nag_dtrtrs.trans"></a>`trans` | `Blas.trans` |  |
| <a name="fld-nag_dtrtrs.unitdiag"></a>`unitDiag` | `bool` |  |

### <a name="val-f07cu"></a>`f07cu`

```sml
val f07cu : {uplo : uplo} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`f07cu {uplo} (fac, x)` computes rank-1 Cholesky update for `A + x x^T`.

**Equivalents** [`Lapack.cholUpdate`](../../../tensor/sig/LAPACK.md#val-cholupdate).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07cu.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_chol_update"></a>`nag_chol_update`

```sml
val nag_chol_update : {uplo : uplo} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`nag_chol_update {uplo} (fac, x)` computes rank-1 Cholesky update ([`f07cu`](#val-f07cu)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_chol_update.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-f07cd"></a>`f07cd`

```sml
val f07cd : {uplo : uplo} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`f07cd {uplo} (fac, x)` computes rank-1 Cholesky downdate for `A - x x^T`.

**Equivalents** [`Lapack.cholDowndate`](../../../tensor/sig/LAPACK.md#val-choldowndate).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f07cd.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_chol_downdate"></a>`nag_chol_downdate`

```sml
val nag_chol_downdate : {uplo : uplo} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`nag_chol_downdate {uplo} (fac, x)` computes rank-1 Cholesky downdate ([`f07cd`](#val-f07cd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_chol_downdate.uplo"></a>`uplo` | `uplo` |  |

---

<sub>Generated by runedoc from lib/compat/nag/linalg/nag\_f07\_sig.sml; do not edit.</sub>
