# signature NAG_F02

[NAG Compatibility: Dense Linear Algebra &amp; Randomized NLA](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_F02**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/linalg/nag\_f02\_sig.sml](../../../../../lib/compat/nag/linalg/nag_f02_sig.sml) |

## Synopsis

```sml
signature NAG_F02
structure NagF02 :> NAG_F02
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagF02`](../str/NagF02.md) | NAG Mark 31.1 Chapter F02 compatibility facade. | [lib/compat/nag/linalg/nag\_f02.sml](../../../../../lib/compat/nag/linalg/nag_f02.sml) |

NAG Mark 31.1 Chapter `F02` eigenvalues, eigenvectors, SVD, and quadratic/
polynomial eigenvalue problem drivers compatibility facade.

**Equivalents** NAG Mark 31.1 `F02` ([`f02fa`](#val-f02fa), [`f02ha`](#val-f02ha), [`f02ea`](#val-f02ea), [`f02ga`](#val-f02ga),
[`f02bj`](#val-f02bj), [`f02gj`](#val-f02gj), [`f02fd`](#val-f02fd), [`f02we`](#val-f02we), [`f02xe`](#val-f02xe), [`f02jc`](#val-f02jc), [`f02jd`](#val-f02jd)); [`Lapack`](../../../tensor/str/Lapack.md).

## Interface

<pre>
signature NAG_F02 =
sig
  type <a href="#type-uplo">uplo</a> = Lapack.uplo
  type <a href="#type-gen_eig_type">gen_eig_type</a> = Lapack.gen_eig_type
  type <a href="#type-svd_mode">svd_mode</a> = Lapack.svd_mode
  type <a href="#type-svd_algo">svd_algo</a> = Lapack.svd_algo
  val <a href="#val-f02fa">f02fa</a> : {<a href="#fld-f02fa.uplo">uplo</a> : uplo} -&gt; Tensor.f64 -&gt; {values : Tensor.f64, vectors : Tensor.f64}
  val <a href="#val-nag_real_symm_all_eigenvalues">nag_real_symm_all_eigenvalues</a> : {<a href="#fld-nag_real_symm_all_eigenvalues.uplo">uplo</a> : uplo} -&gt; Tensor.f64 -&gt; {values : Tensor.f64, vectors : Tensor.f64}
  val <a href="#val-f02ha">f02ha</a> : {<a href="#fld-f02ha.uplo">uplo</a> : uplo} -&gt; Tensor.c128 -&gt; {values : Tensor.f64, vectors : Tensor.c128}
  val <a href="#val-nag_hermitian_all_eigenvalues">nag_hermitian_all_eigenvalues</a> : {<a href="#fld-nag_hermitian_all_eigenvalues.uplo">uplo</a> : uplo} -&gt; Tensor.c128 -&gt; {values : Tensor.f64, vectors : Tensor.c128}
  val <a href="#val-f02ea">f02ea</a> : Tensor.f64 -&gt; {<a href="#fld-f02ea.values">values</a> : Tensor.c128, <a href="#fld-f02ea.leftvectors">leftVectors</a> : Tensor.c128, <a href="#fld-f02ea.rightvectors">rightVectors</a> : Tensor.c128}
  val <a href="#val-nag_real_general_eigenvalues">nag_real_general_eigenvalues</a> : Tensor.f64 -&gt; {<a href="#fld-nag_real_general_eigenvalues.values">values</a> : Tensor.c128, <a href="#fld-nag_real_general_eigenvalues.leftvectors">leftVectors</a> : Tensor.c128, <a href="#fld-nag_real_general_eigenvalues.rightvectors">rightVectors</a> : Tensor.c128}
  val <a href="#val-f02ga">f02ga</a> : Tensor.c128 -&gt; {<a href="#fld-f02ga.values">values</a> : Tensor.c128, <a href="#fld-f02ga.leftvectors">leftVectors</a> : Tensor.c128, <a href="#fld-f02ga.rightvectors">rightVectors</a> : Tensor.c128}
  val <a href="#val-nag_complex_general_eigenvalues">nag_complex_general_eigenvalues</a> : Tensor.c128 -&gt; {<a href="#fld-nag_complex_general_eigenvalues.values">values</a> : Tensor.c128, <a href="#fld-nag_complex_general_eigenvalues.leftvectors">leftVectors</a> : Tensor.c128, <a href="#fld-nag_complex_general_eigenvalues.rightvectors">rightVectors</a> : Tensor.c128}
  val <a href="#val-f02bj">f02bj</a> : Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-f02bj.alpha">alpha</a> : Tensor.c128, <a href="#fld-f02bj.beta">beta</a> : Tensor.f64, <a href="#fld-f02bj.rightvectors">rightVectors</a> : Tensor.c128, <a href="#fld-f02bj.leftvectors">leftVectors</a> : Tensor.c128 option}
  val <a href="#val-nag_real_gen_eigenvalues">nag_real_gen_eigenvalues</a> : Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-nag_real_gen_eigenvalues.alpha">alpha</a> : Tensor.c128, <a href="#fld-nag_real_gen_eigenvalues.beta">beta</a> : Tensor.f64, <a href="#fld-nag_real_gen_eigenvalues.rightvectors">rightVectors</a> : Tensor.c128, <a href="#fld-nag_real_gen_eigenvalues.leftvectors">leftVectors</a> : Tensor.c128 option}
  val <a href="#val-f02gj">f02gj</a> : Tensor.c128 * Tensor.c128 -&gt; {<a href="#fld-f02gj.alpha">alpha</a> : Tensor.c128, <a href="#fld-f02gj.beta">beta</a> : Tensor.c128, <a href="#fld-f02gj.rightvectors">rightVectors</a> : Tensor.c128, <a href="#fld-f02gj.leftvectors">leftVectors</a> : Tensor.c128 option}
  val <a href="#val-nag_complex_gen_eigenvalues">nag_complex_gen_eigenvalues</a> : Tensor.c128 * Tensor.c128 -&gt; {<a href="#fld-nag_complex_gen_eigenvalues.alpha">alpha</a> : Tensor.c128, <a href="#fld-nag_complex_gen_eigenvalues.beta">beta</a> : Tensor.c128, <a href="#fld-nag_complex_gen_eigenvalues.rightvectors">rightVectors</a> : Tensor.c128, <a href="#fld-nag_complex_gen_eigenvalues.leftvectors">leftVectors</a> : Tensor.c128 option}
  val <a href="#val-f02fd">f02fd</a> : {<a href="#fld-f02fd.uplo">uplo</a> : uplo, <a href="#fld-f02fd.itype">itype</a> : gen_eig_type} -&gt; Tensor.f64 * Tensor.f64 -&gt; {values : Tensor.f64, vectors : Tensor.f64}
  val <a href="#val-nag_real_symm_gen_eigenvalues">nag_real_symm_gen_eigenvalues</a> : {<a href="#fld-nag_real_symm_gen_eigenvalues.uplo">uplo</a> : uplo, <a href="#fld-nag_real_symm_gen_eigenvalues.itype">itype</a> : gen_eig_type} -&gt; Tensor.f64 * Tensor.f64 -&gt; {values : Tensor.f64, vectors : Tensor.f64}
  val <a href="#val-f02we">f02we</a> : {<a href="#fld-f02we.mode">mode</a> : svd_mode, <a href="#fld-f02we.algo">algo</a> : svd_algo} -&gt; Tensor.f64 -&gt; {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64}
  val <a href="#val-nag_real_svd">nag_real_svd</a> : {<a href="#fld-nag_real_svd.mode">mode</a> : svd_mode, <a href="#fld-nag_real_svd.algo">algo</a> : svd_algo} -&gt; Tensor.f64 -&gt; {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64}
  val <a href="#val-f02xe">f02xe</a> : {<a href="#fld-f02xe.mode">mode</a> : svd_mode, <a href="#fld-f02xe.algo">algo</a> : svd_algo} -&gt; Tensor.c128 -&gt; {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128}
  val <a href="#val-nag_complex_svd">nag_complex_svd</a> : {<a href="#fld-nag_complex_svd.mode">mode</a> : svd_mode, <a href="#fld-nag_complex_svd.algo">algo</a> : svd_algo} -&gt; Tensor.c128 -&gt; {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128}
  val <a href="#val-f02jc">f02jc</a> : {<a href="#fld-f02jc.m">m</a> : Tensor.f64, <a href="#fld-f02jc.c">c</a> : Tensor.f64, <a href="#fld-f02jc.k">k</a> : Tensor.f64} -&gt; {
    alpha : Tensor.c128, beta : Tensor.f64,
    rightVectors : Tensor.c128, leftVectors : Tensor.c128,
    backwardErrors : Tensor.f64
  }
  val <a href="#val-nag_real_quad_eigenproblem">nag_real_quad_eigenproblem</a> : {<a href="#fld-nag_real_quad_eigenproblem.m">m</a> : Tensor.f64, <a href="#fld-nag_real_quad_eigenproblem.c">c</a> : Tensor.f64, <a href="#fld-nag_real_quad_eigenproblem.k">k</a> : Tensor.f64} -&gt; {
    alpha : Tensor.c128, beta : Tensor.f64,
    rightVectors : Tensor.c128, leftVectors : Tensor.c128,
    backwardErrors : Tensor.f64
  }
  val <a href="#val-f02jd">f02jd</a> : Tensor.f64 list -&gt; {
    <a href="#fld-f02jd.alpha">alpha</a> : Tensor.c128, <a href="#fld-f02jd.beta">beta</a> : Tensor.f64,
    <a href="#fld-f02jd.rightvectors">rightVectors</a> : Tensor.c128, <a href="#fld-f02jd.backwarderrors">backwardErrors</a> : Tensor.f64
  }
  val <a href="#val-nag_real_poly_eigenproblem">nag_real_poly_eigenproblem</a> : Tensor.f64 list -&gt; {
    <a href="#fld-nag_real_poly_eigenproblem.alpha">alpha</a> : Tensor.c128, <a href="#fld-nag_real_poly_eigenproblem.beta">beta</a> : Tensor.f64,
    <a href="#fld-nag_real_poly_eigenproblem.rightvectors">rightVectors</a> : Tensor.c128, <a href="#fld-nag_real_poly_eigenproblem.backwarderrors">backwardErrors</a> : Tensor.f64
  }
end
</pre>

### <a name="type-uplo"></a>`uplo`

```sml
type uplo = Lapack.uplo
```

Triangle selector ([`Lapack.uplo`](../../../tensor/sig/LAPACK.md#type-uplo)).

### <a name="type-gen_eig_type"></a>`gen_eig_type`

```sml
type gen_eig_type = Lapack.gen_eig_type
```

Generalized symmetric eigenproblem type ([`Lapack.gen_eig_type`](../../../tensor/sig/LAPACK.md#type-gen_eig_type)).

### <a name="type-svd_mode"></a>`svd_mode`

```sml
type svd_mode = Lapack.svd_mode
```

SVD output mode ([`Lapack.svd_mode`](../../../tensor/sig/LAPACK.md#type-svd_mode)).

### <a name="type-svd_algo"></a>`svd_algo`

```sml
type svd_algo = Lapack.svd_algo
```

SVD algorithm selector ([`Lapack.svd_algo`](../../../tensor/sig/LAPACK.md#type-svd_algo)).

### <a name="val-f02fa"></a>`f02fa`

```sml
val f02fa : {uplo : uplo} -> Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}
```

`f02fa {uplo} a` computes all eigenvalues and eigenvectors of real symmetric `a`.

**Equivalents** NAG [`f02fa`](#val-f02fa) ([`nag_real_symm_all_eigenvalues`](#val-nag_real_symm_all_eigenvalues)); [`Lapack.eigh`](../../../tensor/sig/LAPACK.md#val-eigh).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f02fa.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_real_symm_all_eigenvalues"></a>`nag_real_symm_all_eigenvalues`

```sml
val nag_real_symm_all_eigenvalues : {uplo : uplo} -> Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}
```

`nag_real_symm_all_eigenvalues {uplo} a` solves real symmetric EVD ([`f02fa`](#val-f02fa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_symm_all_eigenvalues.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-f02ha"></a>`f02ha`

```sml
val f02ha : {uplo : uplo} -> Tensor.c128 -> {values : Tensor.f64, vectors : Tensor.c128}
```

`f02ha {uplo} a` computes all eigenvalues and eigenvectors of Hermitian `a`.

**Equivalents** NAG [`f02ha`](#val-f02ha) ([`nag_hermitian_all_eigenvalues`](#val-nag_hermitian_all_eigenvalues)); [`Lapack.eigh`](../../../tensor/sig/LAPACK.md#val-eigh).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f02ha.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_hermitian_all_eigenvalues"></a>`nag_hermitian_all_eigenvalues`

```sml
val nag_hermitian_all_eigenvalues : {uplo : uplo} -> Tensor.c128 -> {values : Tensor.f64, vectors : Tensor.c128}
```

`nag_hermitian_all_eigenvalues {uplo} a` solves Hermitian EVD ([`f02ha`](#val-f02ha)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_hermitian_all_eigenvalues.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-f02ea"></a>`f02ea`

```sml
val f02ea : Tensor.f64 -> {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128}
```

`f02ea a` computes eigenvalues and left/right eigenvectors of general real `a`.

**Equivalents** NAG [`f02ea`](#val-f02ea) ([`nag_real_general_eigenvalues`](#val-nag_real_general_eigenvalues)); [`Lapack.eigBoth`](../../../tensor/sig/LAPACK.md#val-eigboth).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f02ea.values"></a>`values` | `Tensor.c128` |  |
| <a name="fld-f02ea.leftvectors"></a>`leftVectors` | `Tensor.c128` |  |
| <a name="fld-f02ea.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |

### <a name="val-nag_real_general_eigenvalues"></a>`nag_real_general_eigenvalues`

```sml
val nag_real_general_eigenvalues : Tensor.f64 -> {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128}
```

`nag_real_general_eigenvalues a` solves real general EVD with left and right vectors ([`f02ea`](#val-f02ea)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_general_eigenvalues.values"></a>`values` | `Tensor.c128` |  |
| <a name="fld-nag_real_general_eigenvalues.leftvectors"></a>`leftVectors` | `Tensor.c128` |  |
| <a name="fld-nag_real_general_eigenvalues.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |

### <a name="val-f02ga"></a>`f02ga`

```sml
val f02ga : Tensor.c128 -> {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128}
```

`f02ga a` computes eigenvalues and left/right eigenvectors of general complex `a`.

**Equivalents** NAG [`f02ga`](#val-f02ga) ([`nag_complex_general_eigenvalues`](#val-nag_complex_general_eigenvalues)); [`Lapack.eigBothComplex`](../../../tensor/sig/LAPACK.md#val-eigbothcomplex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f02ga.values"></a>`values` | `Tensor.c128` |  |
| <a name="fld-f02ga.leftvectors"></a>`leftVectors` | `Tensor.c128` |  |
| <a name="fld-f02ga.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |

### <a name="val-nag_complex_general_eigenvalues"></a>`nag_complex_general_eigenvalues`

```sml
val nag_complex_general_eigenvalues : Tensor.c128 -> {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128}
```

`nag_complex_general_eigenvalues a` solves complex general EVD ([`f02ga`](#val-f02ga)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_complex_general_eigenvalues.values"></a>`values` | `Tensor.c128` |  |
| <a name="fld-nag_complex_general_eigenvalues.leftvectors"></a>`leftVectors` | `Tensor.c128` |  |
| <a name="fld-nag_complex_general_eigenvalues.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |

### <a name="val-f02bj"></a>`f02bj`

```sml
val f02bj : Tensor.f64 * Tensor.f64 -> {alpha : Tensor.c128, beta : Tensor.f64, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}
```

`f02bj (a, b)` solves real generalized eigenproblem `beta A x = alpha B x`.

**Equivalents** NAG [`f02bj`](#val-f02bj) ([`nag_real_gen_eigenvalues`](#val-nag_real_gen_eigenvalues)); [`Lapack.eigGen`](../../../tensor/sig/LAPACK.md#val-eiggen).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f02bj.alpha"></a>`alpha` | `Tensor.c128` |  |
| <a name="fld-f02bj.beta"></a>`beta` | `Tensor.f64` |  |
| <a name="fld-f02bj.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |
| <a name="fld-f02bj.leftvectors"></a>`leftVectors` | `Tensor.c128 option` |  |

### <a name="val-nag_real_gen_eigenvalues"></a>`nag_real_gen_eigenvalues`

```sml
val nag_real_gen_eigenvalues : Tensor.f64 * Tensor.f64 -> {alpha : Tensor.c128, beta : Tensor.f64, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}
```

`nag_real_gen_eigenvalues (a, b)` solves real generalized EVD ([`f02bj`](#val-f02bj)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_gen_eigenvalues.alpha"></a>`alpha` | `Tensor.c128` |  |
| <a name="fld-nag_real_gen_eigenvalues.beta"></a>`beta` | `Tensor.f64` |  |
| <a name="fld-nag_real_gen_eigenvalues.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |
| <a name="fld-nag_real_gen_eigenvalues.leftvectors"></a>`leftVectors` | `Tensor.c128 option` |  |

### <a name="val-f02gj"></a>`f02gj`

```sml
val f02gj : Tensor.c128 * Tensor.c128 -> {alpha : Tensor.c128, beta : Tensor.c128, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}
```

`f02gj (a, b)` solves complex generalized eigenproblem `beta A x = alpha B x`.

**Equivalents** NAG [`f02gj`](#val-f02gj) ([`nag_complex_gen_eigenvalues`](#val-nag_complex_gen_eigenvalues)); [`Lapack.eigGenComplex`](../../../tensor/sig/LAPACK.md#val-eiggencomplex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f02gj.alpha"></a>`alpha` | `Tensor.c128` |  |
| <a name="fld-f02gj.beta"></a>`beta` | `Tensor.c128` |  |
| <a name="fld-f02gj.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |
| <a name="fld-f02gj.leftvectors"></a>`leftVectors` | `Tensor.c128 option` |  |

### <a name="val-nag_complex_gen_eigenvalues"></a>`nag_complex_gen_eigenvalues`

```sml
val nag_complex_gen_eigenvalues : Tensor.c128 * Tensor.c128 -> {alpha : Tensor.c128, beta : Tensor.c128, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}
```

`nag_complex_gen_eigenvalues (a, b)` solves complex generalized EVD ([`f02gj`](#val-f02gj)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_complex_gen_eigenvalues.alpha"></a>`alpha` | `Tensor.c128` |  |
| <a name="fld-nag_complex_gen_eigenvalues.beta"></a>`beta` | `Tensor.c128` |  |
| <a name="fld-nag_complex_gen_eigenvalues.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |
| <a name="fld-nag_complex_gen_eigenvalues.leftvectors"></a>`leftVectors` | `Tensor.c128 option` |  |

### <a name="val-f02fd"></a>`f02fd`

```sml
val f02fd : {uplo : uplo, itype : gen_eig_type} -> Tensor.f64 * Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}
```

`f02fd {uplo, itype} (a, b)` solves generalized real symmetric EVD for SPD `b`.

**Equivalents** NAG [`f02fd`](#val-f02fd) ([`nag_real_symm_gen_eigenvalues`](#val-nag_real_symm_gen_eigenvalues)); [`Lapack.eighGen`](../../../tensor/sig/LAPACK.md#val-eighgen).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f02fd.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-f02fd.itype"></a>`itype` | `gen_eig_type` |  |

### <a name="val-nag_real_symm_gen_eigenvalues"></a>`nag_real_symm_gen_eigenvalues`

```sml
val nag_real_symm_gen_eigenvalues : {uplo : uplo, itype : gen_eig_type} -> Tensor.f64 * Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}
```

`nag_real_symm_gen_eigenvalues {uplo, itype} (a, b)` solves generalized symmetric EVD ([`f02fd`](#val-f02fd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_symm_gen_eigenvalues.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-nag_real_symm_gen_eigenvalues.itype"></a>`itype` | `gen_eig_type` |  |

### <a name="val-f02we"></a>`f02we`

```sml
val f02we : {mode : svd_mode, algo : svd_algo} -> Tensor.f64 -> {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64}
```

`f02we {mode, algo} a` computes the real singular value decomposition of `a`.

**Equivalents** NAG [`f02we`](#val-f02we) ([`nag_real_svd`](#val-nag_real_svd)); [`Lapack.svd`](../../../tensor/sig/LAPACK.md#val-svd).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f02we.mode"></a>`mode` | `svd_mode` |  |
| <a name="fld-f02we.algo"></a>`algo` | `svd_algo` |  |

### <a name="val-nag_real_svd"></a>`nag_real_svd`

```sml
val nag_real_svd : {mode : svd_mode, algo : svd_algo} -> Tensor.f64 -> {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64}
```

`nag_real_svd {mode, algo} a` computes real SVD ([`f02we`](#val-f02we)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_svd.mode"></a>`mode` | `svd_mode` |  |
| <a name="fld-nag_real_svd.algo"></a>`algo` | `svd_algo` |  |

### <a name="val-f02xe"></a>`f02xe`

```sml
val f02xe : {mode : svd_mode, algo : svd_algo} -> Tensor.c128 -> {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128}
```

`f02xe {mode, algo} a` computes the complex singular value decomposition of `a`.

**Equivalents** NAG [`f02xe`](#val-f02xe) ([`nag_complex_svd`](#val-nag_complex_svd)); [`Lapack.svd`](../../../tensor/sig/LAPACK.md#val-svd).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f02xe.mode"></a>`mode` | `svd_mode` |  |
| <a name="fld-f02xe.algo"></a>`algo` | `svd_algo` |  |

### <a name="val-nag_complex_svd"></a>`nag_complex_svd`

```sml
val nag_complex_svd : {mode : svd_mode, algo : svd_algo} -> Tensor.c128 -> {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128}
```

`nag_complex_svd {mode, algo} a` computes complex SVD ([`f02xe`](#val-f02xe)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_complex_svd.mode"></a>`mode` | `svd_mode` |  |
| <a name="fld-nag_complex_svd.algo"></a>`algo` | `svd_algo` |  |

### <a name="val-f02jc"></a>`f02jc`

```sml
val f02jc : {m : Tensor.f64, c : Tensor.f64, k : Tensor.f64} -> {
  alpha : Tensor.c128, beta : Tensor.f64,
  rightVectors : Tensor.c128, leftVectors : Tensor.c128,
  backwardErrors : Tensor.f64
}
```

`f02jc {m, c, k}` solves quadratic eigenvalue problem `(lambda^2 M + lambda C + K) x = 0`.

**Equivalents** NAG [`f02jc`](#val-f02jc) ([`nag_real_quad_eigenproblem`](#val-nag_real_quad_eigenproblem)); [`Lapack.qep`](../../../tensor/sig/LAPACK.md#val-qep).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f02jc.m"></a>`m` | `Tensor.f64` |  |
| <a name="fld-f02jc.c"></a>`c` | `Tensor.f64` |  |
| <a name="fld-f02jc.k"></a>`k` | `Tensor.f64` |  |

### <a name="val-nag_real_quad_eigenproblem"></a>`nag_real_quad_eigenproblem`

```sml
val nag_real_quad_eigenproblem : {m : Tensor.f64, c : Tensor.f64, k : Tensor.f64} -> {
  alpha : Tensor.c128, beta : Tensor.f64,
  rightVectors : Tensor.c128, leftVectors : Tensor.c128,
  backwardErrors : Tensor.f64
}
```

`nag_real_quad_eigenproblem {m, c, k}` solves real QEP ([`f02jc`](#val-f02jc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_quad_eigenproblem.m"></a>`m` | `Tensor.f64` |  |
| <a name="fld-nag_real_quad_eigenproblem.c"></a>`c` | `Tensor.f64` |  |
| <a name="fld-nag_real_quad_eigenproblem.k"></a>`k` | `Tensor.f64` |  |

### <a name="val-f02jd"></a>`f02jd`

```sml
val f02jd : Tensor.f64 list -> {
  alpha : Tensor.c128, beta : Tensor.f64,
  rightVectors : Tensor.c128, backwardErrors : Tensor.f64
}
```

`f02jd coeffs` solves polynomial eigenvalue problem `(sum_j lambda^j A_j) x = 0`.

**Equivalents** NAG [`f02jd`](#val-f02jd) ([`nag_real_poly_eigenproblem`](#val-nag_real_poly_eigenproblem)); [`Lapack.pep`](../../../tensor/sig/LAPACK.md#val-pep).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f02jd.alpha"></a>`alpha` | `Tensor.c128` |  |
| <a name="fld-f02jd.beta"></a>`beta` | `Tensor.f64` |  |
| <a name="fld-f02jd.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |
| <a name="fld-f02jd.backwarderrors"></a>`backwardErrors` | `Tensor.f64` |  |

### <a name="val-nag_real_poly_eigenproblem"></a>`nag_real_poly_eigenproblem`

```sml
val nag_real_poly_eigenproblem : Tensor.f64 list -> {
  alpha : Tensor.c128, beta : Tensor.f64,
  rightVectors : Tensor.c128, backwardErrors : Tensor.f64
}
```

`nag_real_poly_eigenproblem coeffs` solves real PEP ([`f02jd`](#val-f02jd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_poly_eigenproblem.alpha"></a>`alpha` | `Tensor.c128` |  |
| <a name="fld-nag_real_poly_eigenproblem.beta"></a>`beta` | `Tensor.f64` |  |
| <a name="fld-nag_real_poly_eigenproblem.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |
| <a name="fld-nag_real_poly_eigenproblem.backwarderrors"></a>`backwardErrors` | `Tensor.f64` |  |

---

<sub>Generated by runedoc from lib/compat/nag/linalg/nag\_f02\_sig.sml; do not edit.</sub>
