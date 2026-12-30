# signature NAG_F04

[NAG Compatibility: Dense Linear Algebra &amp; Randomized NLA](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_F04**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/linalg/nag\_f04\_sig.sml](../../../../../lib/compat/nag/linalg/nag_f04_sig.sml) |

## Synopsis

```sml
signature NAG_F04
structure NagF04 :> NAG_F04
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagF04`](../str/NagF04.md) | NAG Mark 31.1 Chapter F04 compatibility facade. | [lib/compat/nag/linalg/nag\_f04.sml](../../../../../lib/compat/nag/linalg/nag_f04.sml) |

NAG Mark 31.1 Chapter `F04` simultaneous linear equations, Toeplitz
Levinson-Durbin/Trench solvers, and expert iterative refinement facade.

**Equivalents** NAG Mark 31.1 `F04` ([`f04aa`](#val-f04aa), [`f04ba`](#val-f04ba), [`f04bc`](#val-f04bc), [`f04bd`](#val-f04bd),
[`f04be`](#val-f04be), [`f04ea`](#val-f04ea), [`f04eb`](#val-f04eb), [`f04ec`](#val-f04ec), [`f04ff`](#val-f04ff), [`f04fg`](#val-f04fg), [`f04fh`](#val-f04fh), [`f04ja`](#val-f04ja));
[`Lapack`](../../../tensor/str/Lapack.md).

## Interface

<pre>
signature NAG_F04 =
sig
  type <a href="#type-uplo">uplo</a> = Lapack.uplo
  type 'a <a href="#type-expert_solve_result">expert_solve_result</a> = 'a Lapack.expert_solve_result
  val <a href="#val-f04aa">f04aa</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_real_mat_inv">nag_real_mat_inv</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f04ba">f04ba</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_real_lin_eqn">nag_real_lin_eqn</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f04bc">f04bc</a> : {<a href="#fld-f04bc.equilibrate">equilibrate</a> : bool} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-nag_real_lin_eqn_expert">nag_real_lin_eqn_expert</a> : {<a href="#fld-nag_real_lin_eqn_expert.equilibrate">equilibrate</a> : bool} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-f04bd">f04bd</a> : {<a href="#fld-f04bd.uplo">uplo</a> : uplo, <a href="#fld-f04bd.equilibrate">equilibrate</a> : bool} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-nag_real_posdef_lin_eqn_expert">nag_real_posdef_lin_eqn_expert</a> : {<a href="#fld-nag_real_posdef_lin_eqn_expert.uplo">uplo</a> : uplo, <a href="#fld-nag_real_posdef_lin_eqn_expert.equilibrate">equilibrate</a> : bool} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-f04be">f04be</a> : {<a href="#fld-f04be.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-nag_real_symm_lin_eqn_expert">nag_real_symm_lin_eqn_expert</a> : {<a href="#fld-nag_real_symm_lin_eqn_expert.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a expert_solve_result
  val <a href="#val-f04ea">f04ea</a> : {<a href="#fld-f04ea.lower">lower</a> : 'a Tensor.t, <a href="#fld-f04ea.diag">diag</a> : 'a Tensor.t, <a href="#fld-f04ea.upper">upper</a> : 'a Tensor.t, <a href="#fld-f04ea.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-nag_real_tridiag_lin_eqn">nag_real_tridiag_lin_eqn</a> : {<a href="#fld-nag_real_tridiag_lin_eqn.lower">lower</a> : 'a Tensor.t, <a href="#fld-nag_real_tridiag_lin_eqn.diag">diag</a> : 'a Tensor.t, <a href="#fld-nag_real_tridiag_lin_eqn.upper">upper</a> : 'a Tensor.t, <a href="#fld-nag_real_tridiag_lin_eqn.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-f04eb">f04eb</a> : {<a href="#fld-f04eb.diag">diag</a> : 'a Tensor.t, <a href="#fld-f04eb.offdiag">offDiag</a> : 'a Tensor.t, <a href="#fld-f04eb.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-nag_real_spd_tridiag_lin_eqn">nag_real_spd_tridiag_lin_eqn</a> : {<a href="#fld-nag_real_spd_tridiag_lin_eqn.diag">diag</a> : 'a Tensor.t, <a href="#fld-nag_real_spd_tridiag_lin_eqn.offdiag">offDiag</a> : 'a Tensor.t, <a href="#fld-nag_real_spd_tridiag_lin_eqn.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-f04ec">f04ec</a> : {<a href="#fld-f04ec.kl">kl</a> : int, <a href="#fld-f04ec.ku">ku</a> : int, <a href="#fld-f04ec.ab">ab</a> : 'a Tensor.t, <a href="#fld-f04ec.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-nag_real_banded_lin_eqn">nag_real_banded_lin_eqn</a> : {<a href="#fld-nag_real_banded_lin_eqn.kl">kl</a> : int, <a href="#fld-nag_real_banded_lin_eqn.ku">ku</a> : int, <a href="#fld-nag_real_banded_lin_eqn.ab">ab</a> : 'a Tensor.t, <a href="#fld-nag_real_banded_lin_eqn.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-f04ff">f04ff</a> : {<a href="#fld-f04ff.firstcol">firstCol</a> : 'a Tensor.t, <a href="#fld-f04ff.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-nag_real_symm_toeplitz_solve">nag_real_symm_toeplitz_solve</a> : {<a href="#fld-nag_real_symm_toeplitz_solve.firstcol">firstCol</a> : 'a Tensor.t, <a href="#fld-nag_real_symm_toeplitz_solve.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-f04fg">f04fg</a> : {<a href="#fld-f04fg.firstcol">firstCol</a> : 'a Tensor.t, <a href="#fld-f04fg.firstrow">firstRow</a> : 'a Tensor.t, <a href="#fld-f04fg.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-nag_real_gen_toeplitz_solve">nag_real_gen_toeplitz_solve</a> : {<a href="#fld-nag_real_gen_toeplitz_solve.firstcol">firstCol</a> : 'a Tensor.t, <a href="#fld-nag_real_gen_toeplitz_solve.firstrow">firstRow</a> : 'a Tensor.t, <a href="#fld-nag_real_gen_toeplitz_solve.rhs">rhs</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-f04fh">f04fh</a> : {<a href="#fld-f04fh.firstcol">firstCol</a> : 'a Tensor.t, <a href="#fld-f04fh.firstrow">firstRow</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-nag_real_toeplitz_inv">nag_real_toeplitz_inv</a> : {<a href="#fld-nag_real_toeplitz_inv.firstcol">firstCol</a> : 'a Tensor.t, <a href="#fld-nag_real_toeplitz_inv.firstrow">firstRow</a> : 'a Tensor.t option} -&gt; 'a Tensor.t
  val <a href="#val-f04ja">f04ja</a> : {<a href="#fld-f04ja.rcond">rcond</a> : real option} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; {
    solution : 'a Tensor.t,
    residuals : Tensor.f64,
    rank : Tensor.i64,
    singularValues : Tensor.f64
  }
  val <a href="#val-nag_real_lin_lsq">nag_real_lin_lsq</a> : {<a href="#fld-nag_real_lin_lsq.rcond">rcond</a> : real option} -&gt; 'a Tensor.t * 'a Tensor.t -&gt; {
    solution : 'a Tensor.t,
    residuals : Tensor.f64,
    rank : Tensor.i64,
    singularValues : Tensor.f64
  }
end
</pre>

### <a name="type-uplo"></a>`uplo`

```sml
type uplo = Lapack.uplo
```

Triangle selector ([`Lapack.uplo`](../../../tensor/sig/LAPACK.md#type-uplo)).

### <a name="type-expert_solve_result"></a>`expert_solve_result`

```sml
type 'a expert_solve_result = 'a Lapack.expert_solve_result
```

Expert solver result record ([`Lapack.expert_solve_result`](../../../tensor/sig/LAPACK.md#type-expert_solve_result)).

### <a name="val-f04aa"></a>`f04aa`

```sml
val f04aa : 'a Tensor.t -> 'a Tensor.t
```

`f04aa a` computes the matrix inverse `A^-1`.

**Equivalents** NAG [`f04aa`](#val-f04aa) ([`nag_real_mat_inv`](#val-nag_real_mat_inv)); [`Lapack.inv`](../../../tensor/sig/LAPACK.md#val-inv).

### <a name="val-nag_real_mat_inv"></a>`nag_real_mat_inv`

```sml
val nag_real_mat_inv : 'a Tensor.t -> 'a Tensor.t
```

`nag_real_mat_inv a` computes `A^-1` ([`f04aa`](#val-f04aa)).

### <a name="val-f04ba"></a>`f04ba`

```sml
val f04ba : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`f04ba (a, b)` solves linear system `A X = B` via partial-pivoted LU.

**Equivalents** NAG [`f04ba`](#val-f04ba) ([`nag_real_lin_eqn`](#val-nag_real_lin_eqn)); [`Lapack.solve`](../../../tensor/sig/LAPACK.md#val-solve).

### <a name="val-nag_real_lin_eqn"></a>`nag_real_lin_eqn`

```sml
val nag_real_lin_eqn : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_real_lin_eqn (a, b)` solves `A X = B` ([`f04ba`](#val-f04ba)).

### <a name="val-f04bc"></a>`f04bc`

```sml
val f04bc : {equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`f04bc {equilibrate} (a, b)` solves `A X = B` with iterative refinement and Skeel error bounds.

**Equivalents** NAG [`f04bc`](#val-f04bc) ([`nag_real_lin_eqn_expert`](#val-nag_real_lin_eqn_expert)); [`Lapack.gesvx`](../../../tensor/sig/LAPACK.md#val-gesvx).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f04bc.equilibrate"></a>`equilibrate` | `bool` |  |

### <a name="val-nag_real_lin_eqn_expert"></a>`nag_real_lin_eqn_expert`

```sml
val nag_real_lin_eqn_expert : {equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`nag_real_lin_eqn_expert {equilibrate} (a, b)` solves `A X = B` with refinement ([`f04bc`](#val-f04bc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_lin_eqn_expert.equilibrate"></a>`equilibrate` | `bool` |  |

### <a name="val-f04bd"></a>`f04bd`

```sml
val f04bd : {uplo : uplo, equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`f04bd {uplo, equilibrate} (a, b)` solves SPD/HPD `A X = B` with iterative refinement.

**Equivalents** NAG [`f04bd`](#val-f04bd) ([`nag_real_posdef_lin_eqn_expert`](#val-nag_real_posdef_lin_eqn_expert)); [`Lapack.posvx`](../../../tensor/sig/LAPACK.md#val-posvx).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f04bd.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-f04bd.equilibrate"></a>`equilibrate` | `bool` |  |

### <a name="val-nag_real_posdef_lin_eqn_expert"></a>`nag_real_posdef_lin_eqn_expert`

```sml
val nag_real_posdef_lin_eqn_expert : {uplo : uplo, equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`nag_real_posdef_lin_eqn_expert opts (a, b)` solves SPD/HPD `A X = B` ([`f04bd`](#val-f04bd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_posdef_lin_eqn_expert.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-nag_real_posdef_lin_eqn_expert.equilibrate"></a>`equilibrate` | `bool` |  |

### <a name="val-f04be"></a>`f04be`

```sml
val f04be : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`f04be {uplo} (a, b)` solves symmetric `A X = B` with Bunch-Kaufman and iterative refinement.

**Equivalents** NAG [`f04be`](#val-f04be) ([`nag_real_symm_lin_eqn_expert`](#val-nag_real_symm_lin_eqn_expert)); [`Lapack.sysvx`](../../../tensor/sig/LAPACK.md#val-sysvx).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f04be.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_real_symm_lin_eqn_expert"></a>`nag_real_symm_lin_eqn_expert`

```sml
val nag_real_symm_lin_eqn_expert : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result
```

`nag_real_symm_lin_eqn_expert {uplo} (a, b)` solves symmetric `A X = B` ([`f04be`](#val-f04be)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_symm_lin_eqn_expert.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-f04ea"></a>`f04ea`

```sml
val f04ea : {lower : 'a Tensor.t, diag : 'a Tensor.t, upper : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`f04ea args` solves a general tridiagonal system in O(n).

**Equivalents** NAG [`f04ea`](#val-f04ea) ([`nag_real_tridiag_lin_eqn`](#val-nag_real_tridiag_lin_eqn)); [`Lapack.solveTridiagonal`](../../../tensor/sig/LAPACK.md#val-solvetridiagonal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f04ea.lower"></a>`lower` | `'a Tensor.t` |  |
| <a name="fld-f04ea.diag"></a>`diag` | `'a Tensor.t` |  |
| <a name="fld-f04ea.upper"></a>`upper` | `'a Tensor.t` |  |
| <a name="fld-f04ea.rhs"></a>`rhs` | `'a Tensor.t` |  |

### <a name="val-nag_real_tridiag_lin_eqn"></a>`nag_real_tridiag_lin_eqn`

```sml
val nag_real_tridiag_lin_eqn : {lower : 'a Tensor.t, diag : 'a Tensor.t, upper : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`nag_real_tridiag_lin_eqn args` solves a general tridiagonal system ([`f04ea`](#val-f04ea)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_tridiag_lin_eqn.lower"></a>`lower` | `'a Tensor.t` |  |
| <a name="fld-nag_real_tridiag_lin_eqn.diag"></a>`diag` | `'a Tensor.t` |  |
| <a name="fld-nag_real_tridiag_lin_eqn.upper"></a>`upper` | `'a Tensor.t` |  |
| <a name="fld-nag_real_tridiag_lin_eqn.rhs"></a>`rhs` | `'a Tensor.t` |  |

### <a name="val-f04eb"></a>`f04eb`

```sml
val f04eb : {diag : 'a Tensor.t, offDiag : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`f04eb args` solves an SPD/HPD tridiagonal system in O(n).

**Equivalents** NAG [`f04eb`](#val-f04eb) ([`nag_real_spd_tridiag_lin_eqn`](#val-nag_real_spd_tridiag_lin_eqn)); [`Lapack.solveSpdTridiagonal`](../../../tensor/sig/LAPACK.md#val-solvespdtridiagonal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f04eb.diag"></a>`diag` | `'a Tensor.t` |  |
| <a name="fld-f04eb.offdiag"></a>`offDiag` | `'a Tensor.t` |  |
| <a name="fld-f04eb.rhs"></a>`rhs` | `'a Tensor.t` |  |

### <a name="val-nag_real_spd_tridiag_lin_eqn"></a>`nag_real_spd_tridiag_lin_eqn`

```sml
val nag_real_spd_tridiag_lin_eqn : {diag : 'a Tensor.t, offDiag : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`nag_real_spd_tridiag_lin_eqn args` solves an SPD/HPD tridiagonal system ([`f04eb`](#val-f04eb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_spd_tridiag_lin_eqn.diag"></a>`diag` | `'a Tensor.t` |  |
| <a name="fld-nag_real_spd_tridiag_lin_eqn.offdiag"></a>`offDiag` | `'a Tensor.t` |  |
| <a name="fld-nag_real_spd_tridiag_lin_eqn.rhs"></a>`rhs` | `'a Tensor.t` |  |

### <a name="val-f04ec"></a>`f04ec`

```sml
val f04ec : {kl : int, ku : int, ab : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`f04ec args` solves a general banded system in `[kl + ku + 1, n]` band layout.

**Equivalents** NAG [`f04ec`](#val-f04ec) ([`nag_real_banded_lin_eqn`](#val-nag_real_banded_lin_eqn)); [`Lapack.solveBanded`](../../../tensor/sig/LAPACK.md#val-solvebanded).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f04ec.kl"></a>`kl` | `int` |  |
| <a name="fld-f04ec.ku"></a>`ku` | `int` |  |
| <a name="fld-f04ec.ab"></a>`ab` | `'a Tensor.t` |  |
| <a name="fld-f04ec.rhs"></a>`rhs` | `'a Tensor.t` |  |

### <a name="val-nag_real_banded_lin_eqn"></a>`nag_real_banded_lin_eqn`

```sml
val nag_real_banded_lin_eqn : {kl : int, ku : int, ab : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`nag_real_banded_lin_eqn args` solves a general banded system ([`f04ec`](#val-f04ec)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_banded_lin_eqn.kl"></a>`kl` | `int` |  |
| <a name="fld-nag_real_banded_lin_eqn.ku"></a>`ku` | `int` |  |
| <a name="fld-nag_real_banded_lin_eqn.ab"></a>`ab` | `'a Tensor.t` |  |
| <a name="fld-nag_real_banded_lin_eqn.rhs"></a>`rhs` | `'a Tensor.t` |  |

### <a name="val-f04ff"></a>`f04ff`

```sml
val f04ff : {firstCol : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`f04ff {firstCol, rhs}` solves a symmetric/Hermitian Toeplitz system via Levinson-Durbin.

**Equivalents** NAG [`f04ff`](#val-f04ff) ([`nag_real_symm_toeplitz_solve`](#val-nag_real_symm_toeplitz_solve)); [`Lapack.solveToeplitz`](../../../tensor/sig/LAPACK.md#val-solvetoeplitz).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f04ff.firstcol"></a>`firstCol` | `'a Tensor.t` |  |
| <a name="fld-f04ff.rhs"></a>`rhs` | `'a Tensor.t` |  |

### <a name="val-nag_real_symm_toeplitz_solve"></a>`nag_real_symm_toeplitz_solve`

```sml
val nag_real_symm_toeplitz_solve : {firstCol : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`nag_real_symm_toeplitz_solve args` solves a symmetric Toeplitz system ([`f04ff`](#val-f04ff)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_symm_toeplitz_solve.firstcol"></a>`firstCol` | `'a Tensor.t` |  |
| <a name="fld-nag_real_symm_toeplitz_solve.rhs"></a>`rhs` | `'a Tensor.t` |  |

### <a name="val-f04fg"></a>`f04fg`

```sml
val f04fg : {firstCol : 'a Tensor.t, firstRow : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`f04fg {firstCol, firstRow, rhs}` solves a general nonsymmetric Toeplitz system in O(n^2).

**Equivalents** NAG [`f04fg`](#val-f04fg) ([`nag_real_gen_toeplitz_solve`](#val-nag_real_gen_toeplitz_solve)); [`Lapack.solveToeplitz`](../../../tensor/sig/LAPACK.md#val-solvetoeplitz).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f04fg.firstcol"></a>`firstCol` | `'a Tensor.t` |  |
| <a name="fld-f04fg.firstrow"></a>`firstRow` | `'a Tensor.t` |  |
| <a name="fld-f04fg.rhs"></a>`rhs` | `'a Tensor.t` |  |

### <a name="val-nag_real_gen_toeplitz_solve"></a>`nag_real_gen_toeplitz_solve`

```sml
val nag_real_gen_toeplitz_solve : {firstCol : 'a Tensor.t, firstRow : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t
```

`nag_real_gen_toeplitz_solve args` solves a general Toeplitz system ([`f04fg`](#val-f04fg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_gen_toeplitz_solve.firstcol"></a>`firstCol` | `'a Tensor.t` |  |
| <a name="fld-nag_real_gen_toeplitz_solve.firstrow"></a>`firstRow` | `'a Tensor.t` |  |
| <a name="fld-nag_real_gen_toeplitz_solve.rhs"></a>`rhs` | `'a Tensor.t` |  |

### <a name="val-f04fh"></a>`f04fh`

```sml
val f04fh : {firstCol : 'a Tensor.t, firstRow : 'a Tensor.t option} -> 'a Tensor.t
```

`f04fh {firstCol, firstRow}` computes the explicit inverse of a Toeplitz matrix via Trench.

**Equivalents** NAG [`f04fh`](#val-f04fh) ([`nag_real_toeplitz_inv`](#val-nag_real_toeplitz_inv)); [`Lapack.invToeplitz`](../../../tensor/sig/LAPACK.md#val-invtoeplitz).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f04fh.firstcol"></a>`firstCol` | `'a Tensor.t` |  |
| <a name="fld-f04fh.firstrow"></a>`firstRow` | `'a Tensor.t option` |  |

### <a name="val-nag_real_toeplitz_inv"></a>`nag_real_toeplitz_inv`

```sml
val nag_real_toeplitz_inv : {firstCol : 'a Tensor.t, firstRow : 'a Tensor.t option} -> 'a Tensor.t
```

`nag_real_toeplitz_inv args` computes explicit Toeplitz inverse ([`f04fh`](#val-f04fh)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_toeplitz_inv.firstcol"></a>`firstCol` | `'a Tensor.t` |  |
| <a name="fld-nag_real_toeplitz_inv.firstrow"></a>`firstRow` | `'a Tensor.t option` |  |

### <a name="val-f04ja"></a>`f04ja`

```sml
val f04ja : {rcond : real option} -> 'a Tensor.t * 'a Tensor.t -> {
  solution : 'a Tensor.t,
  residuals : Tensor.f64,
  rank : Tensor.i64,
  singularValues : Tensor.f64
}
```

`f04ja {rcond} (a, b)` solves minimum-norm linear least squares `min ||A X - B||_2`.

**Equivalents** NAG [`f04ja`](#val-f04ja) ([`nag_real_lin_lsq`](#val-nag_real_lin_lsq)); [`Lapack.lstsq`](../../../tensor/sig/LAPACK.md#val-lstsq).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f04ja.rcond"></a>`rcond` | `real option` |  |

### <a name="val-nag_real_lin_lsq"></a>`nag_real_lin_lsq`

```sml
val nag_real_lin_lsq : {rcond : real option} -> 'a Tensor.t * 'a Tensor.t -> {
  solution : 'a Tensor.t,
  residuals : Tensor.f64,
  rank : Tensor.i64,
  singularValues : Tensor.f64
}
```

`nag_real_lin_lsq {rcond} (a, b)` solves minimum-norm least squares ([`f04ja`](#val-f04ja)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_lin_lsq.rcond"></a>`rcond` | `real option` |  |

---

<sub>Generated by runedoc from lib/compat/nag/linalg/nag\_f04\_sig.sml; do not edit.</sub>
