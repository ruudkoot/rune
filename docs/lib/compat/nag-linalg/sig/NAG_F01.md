# signature NAG_F01

[NAG Compatibility: Dense Linear Algebra &amp; Randomized NLA](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_F01**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 77 of 77 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/linalg/nag\_f01\_sig.sml](../../../../../lib/compat/nag/linalg/nag_f01_sig.sml) |

## Synopsis

```sml
signature NAG_F01
structure NagF01 :> NAG_F01
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagF01`](../str/NagF01.md) | NAG Mark 31.1 Chapter F01 compatibility facade. | [lib/compat/nag/linalg/nag\_f01.sml](../../../../../lib/compat/nag/linalg/nag_f01.sml) |

NAG Mark 31.1 Chapter `F01` matrix operations, matrix functions, Frechet
derivatives, Riccati equations, and storage conversions compatibility facade.

**Equivalents** NAG Mark 31.1 `F01` ([`f01ec`](#val-f01ec), [`f01fc`](#val-f01fc), [`f01ej`](#val-f01ej), [`f01fj`](#val-f01fj),
[`f01en`](#val-f01en), [`f01fn`](#val-f01fn), [`f01em`](#val-f01em), [`f01el`](#val-f01el), [`f01ek`](#val-f01ek), [`f01eh`](#val-f01eh), [`f01eq`](#val-f01eq), [`f01fq`](#val-f01fq),
[`f01ef`](#val-f01ef), [`f01ff`](#val-f01ff), [`f01gb`](#val-f01gb), [`f01hb`](#val-f01hb), [`f01jd`](#val-f01jd), [`f01kd`](#val-f01kd), [`f01jf`](#val-f01jf), [`f01kf`](#val-f01kf),
[`f01ga`](#val-f01ga), [`f01jc`](#val-f01jc), [`f01je`](#val-f01je)); [`Lapack`](../../../tensor/str/Lapack.md).

## Contents

[Matrix functions](#matrix-functions) &middot;
[Frechet derivatives &amp; condition numbers](#frechet-derivatives--condition-numbers) &middot;
[Polar, Sylvester, Lyapunov &amp; Riccati equations](#polar-sylvester-lyapunov--riccati-equations) &middot;
[Storage format conversions](#storage-format-conversions)

## Interface

<pre>
signature NAG_F01 =
sig
  type <a href="#type-uplo">uplo</a> = Lapack.uplo
  type <a href="#type-trans">trans</a> = Blas.trans
  type <a href="#type-side">side</a> = Blas.side
  type <a href="#type-pack_kind">pack_kind</a> = Lapack.pack_kind
  type 'a <a href="#type-banded">banded</a> = 'a Blas.banded
  type 'a <a href="#type-packed">packed</a> = 'a Blas.packed
  type 'a <a href="#type-rfp">rfp</a> = 'a Lapack.rfp
  val <a href="#val-f01ec">f01ec</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_real_mat_exp">nag_real_mat_exp</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-f01fc">f01fc</a> : Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-nag_complex_mat_exp">nag_complex_mat_exp</a> : Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-f01ej">f01ej</a> : Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-nag_real_mat_log">nag_real_mat_log</a> : Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-f01fj">f01fj</a> : Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-nag_complex_mat_log">nag_complex_mat_log</a> : Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-f01en">f01en</a> : Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-nag_real_mat_sqrt">nag_real_mat_sqrt</a> : Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-f01fn">f01fn</a> : Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-nag_complex_mat_sqrt">nag_complex_mat_sqrt</a> : Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-f01em">f01em</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_real_mat_sin">nag_real_mat_sin</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-f01el">f01el</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_real_mat_cos">nag_real_mat_cos</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-f01ek">f01ek</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_real_mat_sinh">nag_real_mat_sinh</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-f01eh">f01eh</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_real_mat_cosh">nag_real_mat_cosh</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-f01eq">f01eq</a> : Tensor.f64 * real -&gt; Tensor.c128
  val <a href="#val-nag_real_mat_pow">nag_real_mat_pow</a> : Tensor.f64 * real -&gt; Tensor.c128
  val <a href="#val-f01fq">f01fq</a> : Tensor.c128 * real -&gt; Tensor.c128
  val <a href="#val-nag_complex_mat_pow">nag_complex_mat_pow</a> : Tensor.c128 * real -&gt; Tensor.c128
  val <a href="#val-f01ef">f01ef</a> : {<a href="#fld-f01ef.f">f</a> : TensorDtype.complex128 -&gt; TensorDtype.complex128,
               <a href="#fld-f01ef.deriv">deriv</a> : (int * TensorDtype.complex128 -&gt; TensorDtype.complex128) option} -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-nag_real_mat_fun">nag_real_mat_fun</a> : {<a href="#fld-nag_real_mat_fun.f">f</a> : TensorDtype.complex128 -&gt; TensorDtype.complex128,
                          <a href="#fld-nag_real_mat_fun.deriv">deriv</a> : (int * TensorDtype.complex128 -&gt; TensorDtype.complex128) option} -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-f01ff">f01ff</a> : {<a href="#fld-f01ff.f">f</a> : TensorDtype.complex128 -&gt; TensorDtype.complex128,
               <a href="#fld-f01ff.deriv">deriv</a> : (int * TensorDtype.complex128 -&gt; TensorDtype.complex128) option} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-nag_complex_mat_fun">nag_complex_mat_fun</a> : {<a href="#fld-nag_complex_mat_fun.f">f</a> : TensorDtype.complex128 -&gt; TensorDtype.complex128,
                             <a href="#fld-nag_complex_mat_fun.deriv">deriv</a> : (int * TensorDtype.complex128 -&gt; TensorDtype.complex128) option} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-f01gb">f01gb</a> : Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-f01gb.value">value</a> : Tensor.f64, <a href="#fld-f01gb.frechet">frechet</a> : Tensor.f64}
  val <a href="#val-nag_real_mat_exp_frechet">nag_real_mat_exp_frechet</a> : Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-nag_real_mat_exp_frechet.value">value</a> : Tensor.f64, <a href="#fld-nag_real_mat_exp_frechet.frechet">frechet</a> : Tensor.f64}
  val <a href="#val-f01hb">f01hb</a> : Tensor.c128 * Tensor.c128 -&gt; {<a href="#fld-f01hb.value">value</a> : Tensor.c128, <a href="#fld-f01hb.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-nag_complex_mat_exp_frechet">nag_complex_mat_exp_frechet</a> : Tensor.c128 * Tensor.c128 -&gt; {<a href="#fld-nag_complex_mat_exp_frechet.value">value</a> : Tensor.c128, <a href="#fld-nag_complex_mat_exp_frechet.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-f01jd">f01jd</a> : Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-f01jd.value">value</a> : Tensor.c128, <a href="#fld-f01jd.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-nag_real_mat_log_frechet">nag_real_mat_log_frechet</a> : Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-nag_real_mat_log_frechet.value">value</a> : Tensor.c128, <a href="#fld-nag_real_mat_log_frechet.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-f01kd">f01kd</a> : Tensor.c128 * Tensor.c128 -&gt; {<a href="#fld-f01kd.value">value</a> : Tensor.c128, <a href="#fld-f01kd.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-nag_complex_mat_log_frechet">nag_complex_mat_log_frechet</a> : Tensor.c128 * Tensor.c128 -&gt; {<a href="#fld-nag_complex_mat_log_frechet.value">value</a> : Tensor.c128, <a href="#fld-nag_complex_mat_log_frechet.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-f01jf">f01jf</a> : Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-f01jf.value">value</a> : Tensor.c128, <a href="#fld-f01jf.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-nag_real_mat_sqrt_frechet">nag_real_mat_sqrt_frechet</a> : Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-nag_real_mat_sqrt_frechet.value">value</a> : Tensor.c128, <a href="#fld-nag_real_mat_sqrt_frechet.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-f01kf">f01kf</a> : Tensor.c128 * Tensor.c128 -&gt; {<a href="#fld-f01kf.value">value</a> : Tensor.c128, <a href="#fld-f01kf.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-nag_complex_mat_sqrt_frechet">nag_complex_mat_sqrt_frechet</a> : Tensor.c128 * Tensor.c128 -&gt; {<a href="#fld-nag_complex_mat_sqrt_frechet.value">value</a> : Tensor.c128, <a href="#fld-nag_complex_mat_sqrt_frechet.frechet">frechet</a> : Tensor.c128}
  val <a href="#val-f01ga">f01ga</a> : Tensor.f64 -&gt; real
  val <a href="#val-nag_real_mat_exp_cond">nag_real_mat_exp_cond</a> : Tensor.f64 -&gt; real
  val <a href="#val-f01jc">f01jc</a> : Tensor.c128 -&gt; real
  val <a href="#val-nag_complex_mat_log_cond">nag_complex_mat_log_cond</a> : Tensor.c128 -&gt; real
  val <a href="#val-f01je">f01je</a> : Tensor.c128 -&gt; real
  val <a href="#val-nag_complex_mat_sqrt_cond">nag_complex_mat_sqrt_cond</a> : Tensor.c128 -&gt; real
  val <a href="#val-f01fa">f01fa</a> : {<a href="#fld-f01fa.side">side</a> : side} -&gt; 'a Tensor.t -&gt; {u : 'a Tensor.t, p : 'a Tensor.t}
  val <a href="#val-nag_polar">nag_polar</a> : {<a href="#fld-nag_polar.side">side</a> : side} -&gt; 'a Tensor.t -&gt; {u : 'a Tensor.t, p : 'a Tensor.t}
  val <a href="#val-f01fb">f01fb</a> : 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_sylvester">nag_sylvester</a> : 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f01ag">f01ag</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_lyapunov_continuous">nag_lyapunov_continuous</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f01ah">f01ah</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_lyapunov_discrete">nag_lyapunov_discrete</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f01ab">f01ab</a> : {<a href="#fld-f01ab.a">a</a> : Tensor.f64, <a href="#fld-f01ab.b">b</a> : Tensor.f64, <a href="#fld-f01ab.q">q</a> : Tensor.f64, <a href="#fld-f01ab.r">r</a> : Tensor.f64, <a href="#fld-f01ab.s">s</a> : Tensor.f64 option} -&gt; Tensor.f64
  val <a href="#val-nag_care">nag_care</a> : {<a href="#fld-nag_care.a">a</a> : Tensor.f64, <a href="#fld-nag_care.b">b</a> : Tensor.f64, <a href="#fld-nag_care.q">q</a> : Tensor.f64, <a href="#fld-nag_care.r">r</a> : Tensor.f64, <a href="#fld-nag_care.s">s</a> : Tensor.f64 option} -&gt; Tensor.f64
  val <a href="#val-f01ac">f01ac</a> : {<a href="#fld-f01ac.a">a</a> : Tensor.f64, <a href="#fld-f01ac.b">b</a> : Tensor.f64, <a href="#fld-f01ac.q">q</a> : Tensor.f64, <a href="#fld-f01ac.r">r</a> : Tensor.f64, <a href="#fld-f01ac.s">s</a> : Tensor.f64 option} -&gt; Tensor.f64
  val <a href="#val-nag_dare">nag_dare</a> : {<a href="#fld-nag_dare.a">a</a> : Tensor.f64, <a href="#fld-nag_dare.b">b</a> : Tensor.f64, <a href="#fld-nag_dare.q">q</a> : Tensor.f64, <a href="#fld-nag_dare.r">r</a> : Tensor.f64, <a href="#fld-nag_dare.s">s</a> : Tensor.f64 option} -&gt; Tensor.f64
  val <a href="#val-f01za">f01za</a> : {<a href="#fld-f01za.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; 'a packed
  val <a href="#val-nag_full_to_packed">nag_full_to_packed</a> : {<a href="#fld-nag_full_to_packed.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; 'a packed
  val <a href="#val-f01zb">f01zb</a> : {<a href="#fld-f01zb.kind">kind</a> : pack_kind} -&gt; 'a packed -&gt; 'a Tensor.t
  val <a href="#val-nag_packed_to_full">nag_packed_to_full</a> : {<a href="#fld-nag_packed_to_full.kind">kind</a> : pack_kind} -&gt; 'a packed -&gt; 'a Tensor.t
  val <a href="#val-f01zc">f01zc</a> : {<a href="#fld-f01zc.kl">kl</a> : int, <a href="#fld-f01zc.ku">ku</a> : int} -&gt; 'a Tensor.t -&gt; 'a banded
  val <a href="#val-nag_full_to_banded">nag_full_to_banded</a> : {<a href="#fld-nag_full_to_banded.kl">kl</a> : int, <a href="#fld-nag_full_to_banded.ku">ku</a> : int} -&gt; 'a Tensor.t -&gt; 'a banded
  val <a href="#val-f01zd">f01zd</a> : 'a banded -&gt; 'a Tensor.t
  val <a href="#val-nag_banded_to_full">nag_banded_to_full</a> : 'a banded -&gt; 'a Tensor.t
  val <a href="#val-f01ze">f01ze</a> : {<a href="#fld-f01ze.transr">transr</a> : trans, <a href="#fld-f01ze.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; 'a rfp
  val <a href="#val-nag_full_to_rfp">nag_full_to_rfp</a> : {<a href="#fld-nag_full_to_rfp.transr">transr</a> : trans, <a href="#fld-nag_full_to_rfp.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; 'a rfp
  val <a href="#val-f01zf">f01zf</a> : {<a href="#fld-f01zf.kind">kind</a> : pack_kind} -&gt; 'a rfp -&gt; 'a Tensor.t
  val <a href="#val-nag_rfp_to_full">nag_rfp_to_full</a> : {<a href="#fld-nag_rfp_to_full.kind">kind</a> : pack_kind} -&gt; 'a rfp -&gt; 'a Tensor.t
end
</pre>

### <a name="type-uplo"></a>`uplo`

```sml
type uplo = Lapack.uplo
```

Triangle selector ([`Lapack.uplo`](../../../tensor/sig/LAPACK.md#type-uplo)).

### <a name="type-trans"></a>`trans`

```sml
type trans = Blas.trans
```

Matrix transpose selector ([`Blas.trans`](../../../tensor/sig/BLAS.md#type-trans)).

### <a name="type-side"></a>`side`

```sml
type side = Blas.side
```

Side selector ([`Blas.side`](../../../tensor/sig/BLAS.md#type-side)).

### <a name="type-pack_kind"></a>`pack_kind`

```sml
type pack_kind = Lapack.pack_kind
```

Packed/banded/RFP symmetry interpretation ([`Lapack.pack_kind`](../../../tensor/sig/LAPACK.md#type-pack_kind)).

### <a name="type-banded"></a>`banded`

```sml
type 'a banded = 'a Blas.banded
```

General banded matrix descriptor ([`Blas.banded`](../../../tensor/sig/BLAS.md#type-banded)).

### <a name="type-packed"></a>`packed`

```sml
type 'a packed = 'a Blas.packed
```

Packed triangular/symmetric/Hermitian descriptor ([`Blas.packed`](../../../tensor/sig/BLAS.md#type-packed)).

### <a name="type-rfp"></a>`rfp`

```sml
type 'a rfp = 'a Lapack.rfp
```

Rectangular Full Packed descriptor ([`Lapack.rfp`](../../../tensor/sig/LAPACK.md#type-rfp)).

## Matrix functions

### <a name="val-f01ec"></a>`f01ec`

```sml
val f01ec : Tensor.f64 -> Tensor.f64
```

`f01ec a` computes the real matrix exponential `expm(A)`.

**Equivalents** NAG [`f01ec`](#val-f01ec) ([`nag_real_mat_exp`](#val-nag_real_mat_exp)); [`Lapack.expm`](../../../tensor/sig/LAPACK.md#val-expm).

### <a name="val-nag_real_mat_exp"></a>`nag_real_mat_exp`

```sml
val nag_real_mat_exp : Tensor.f64 -> Tensor.f64
```

`nag_real_mat_exp a` computes the real matrix exponential ([`f01ec`](#val-f01ec)).

### <a name="val-f01fc"></a>`f01fc`

```sml
val f01fc : Tensor.c128 -> Tensor.c128
```

`f01fc a` computes the complex matrix exponential `expm(A)`.

**Equivalents** NAG [`f01fc`](#val-f01fc) ([`nag_complex_mat_exp`](#val-nag_complex_mat_exp)); [`Lapack.expm`](../../../tensor/sig/LAPACK.md#val-expm).

### <a name="val-nag_complex_mat_exp"></a>`nag_complex_mat_exp`

```sml
val nag_complex_mat_exp : Tensor.c128 -> Tensor.c128
```

`nag_complex_mat_exp a` computes the complex matrix exponential ([`f01fc`](#val-f01fc)).

### <a name="val-f01ej"></a>`f01ej`

```sml
val f01ej : Tensor.f64 -> Tensor.c128
```

`f01ej a` computes the principal matrix logarithm of real matrix `a`.

**Equivalents** NAG [`f01ej`](#val-f01ej) ([`nag_real_mat_log`](#val-nag_real_mat_log)); [`Lapack.logmReal`](../../../tensor/sig/LAPACK.md#val-logmreal).

### <a name="val-nag_real_mat_log"></a>`nag_real_mat_log`

```sml
val nag_real_mat_log : Tensor.f64 -> Tensor.c128
```

`nag_real_mat_log a` computes the principal matrix logarithm of real `a` ([`f01ej`](#val-f01ej)).

### <a name="val-f01fj"></a>`f01fj`

```sml
val f01fj : Tensor.c128 -> Tensor.c128
```

`f01fj a` computes the principal matrix logarithm of complex matrix `a`.

**Equivalents** NAG [`f01fj`](#val-f01fj) ([`nag_complex_mat_log`](#val-nag_complex_mat_log)); [`Lapack.logm`](../../../tensor/sig/LAPACK.md#val-logm).

### <a name="val-nag_complex_mat_log"></a>`nag_complex_mat_log`

```sml
val nag_complex_mat_log : Tensor.c128 -> Tensor.c128
```

`nag_complex_mat_log a` computes the principal complex matrix logarithm ([`f01fj`](#val-f01fj)).

### <a name="val-f01en"></a>`f01en`

```sml
val f01en : Tensor.f64 -> Tensor.c128
```

`f01en a` computes the principal matrix square root of real matrix `a`.

**Equivalents** NAG [`f01en`](#val-f01en) ([`nag_real_mat_sqrt`](#val-nag_real_mat_sqrt)); [`Lapack.sqrtmReal`](../../../tensor/sig/LAPACK.md#val-sqrtmreal).

### <a name="val-nag_real_mat_sqrt"></a>`nag_real_mat_sqrt`

```sml
val nag_real_mat_sqrt : Tensor.f64 -> Tensor.c128
```

`nag_real_mat_sqrt a` computes the principal matrix square root of real `a` ([`f01en`](#val-f01en)).

### <a name="val-f01fn"></a>`f01fn`

```sml
val f01fn : Tensor.c128 -> Tensor.c128
```

`f01fn a` computes the principal matrix square root of complex matrix `a`.

**Equivalents** NAG [`f01fn`](#val-f01fn) ([`nag_complex_mat_sqrt`](#val-nag_complex_mat_sqrt)); [`Lapack.sqrtm`](../../../tensor/sig/LAPACK.md#val-sqrtm).

### <a name="val-nag_complex_mat_sqrt"></a>`nag_complex_mat_sqrt`

```sml
val nag_complex_mat_sqrt : Tensor.c128 -> Tensor.c128
```

`nag_complex_mat_sqrt a` computes the principal complex matrix square root ([`f01fn`](#val-f01fn)).

### <a name="val-f01em"></a>`f01em`

```sml
val f01em : Tensor.f64 -> Tensor.f64
```

`f01em a` computes the real matrix sine `sin(A)`.

**Equivalents** NAG [`f01em`](#val-f01em) ([`nag_real_mat_sin`](#val-nag_real_mat_sin)); [`Lapack.sinm`](../../../tensor/sig/LAPACK.md#val-sinm).

### <a name="val-nag_real_mat_sin"></a>`nag_real_mat_sin`

```sml
val nag_real_mat_sin : Tensor.f64 -> Tensor.f64
```

`nag_real_mat_sin a` computes the real matrix sine ([`f01em`](#val-f01em)).

### <a name="val-f01el"></a>`f01el`

```sml
val f01el : Tensor.f64 -> Tensor.f64
```

`f01el a` computes the real matrix cosine `cos(A)`.

**Equivalents** NAG [`f01el`](#val-f01el) ([`nag_real_mat_cos`](#val-nag_real_mat_cos)); [`Lapack.cosm`](../../../tensor/sig/LAPACK.md#val-cosm).

### <a name="val-nag_real_mat_cos"></a>`nag_real_mat_cos`

```sml
val nag_real_mat_cos : Tensor.f64 -> Tensor.f64
```

`nag_real_mat_cos a` computes the real matrix cosine ([`f01el`](#val-f01el)).

### <a name="val-f01ek"></a>`f01ek`

```sml
val f01ek : Tensor.f64 -> Tensor.f64
```

`f01ek a` computes the real hyperbolic matrix sine `sinh(A)`.

**Equivalents** NAG [`f01ek`](#val-f01ek) ([`nag_real_mat_sinh`](#val-nag_real_mat_sinh)); [`Lapack.sinhm`](../../../tensor/sig/LAPACK.md#val-sinhm).

### <a name="val-nag_real_mat_sinh"></a>`nag_real_mat_sinh`

```sml
val nag_real_mat_sinh : Tensor.f64 -> Tensor.f64
```

`nag_real_mat_sinh a` computes the real hyperbolic matrix sine ([`f01ek`](#val-f01ek)).

### <a name="val-f01eh"></a>`f01eh`

```sml
val f01eh : Tensor.f64 -> Tensor.f64
```

`f01eh a` computes the real hyperbolic matrix cosine `cosh(A)`.

**Equivalents** NAG [`f01eh`](#val-f01eh) ([`nag_real_mat_cosh`](#val-nag_real_mat_cosh)); [`Lapack.coshm`](../../../tensor/sig/LAPACK.md#val-coshm).

### <a name="val-nag_real_mat_cosh"></a>`nag_real_mat_cosh`

```sml
val nag_real_mat_cosh : Tensor.f64 -> Tensor.f64
```

`nag_real_mat_cosh a` computes the real hyperbolic matrix cosine ([`f01eh`](#val-f01eh)).

### <a name="val-f01eq"></a>`f01eq`

```sml
val f01eq : Tensor.f64 * real -> Tensor.c128
```

`f01eq (a, p)` computes the principal real matrix power `A^p` of real matrix `a`.

**Equivalents** NAG [`f01eq`](#val-f01eq) ([`nag_real_mat_pow`](#val-nag_real_mat_pow)); [`Lapack.matrixRealPowerReal`](../../../tensor/sig/LAPACK.md#val-matrixrealpowerreal).

### <a name="val-nag_real_mat_pow"></a>`nag_real_mat_pow`

```sml
val nag_real_mat_pow : Tensor.f64 * real -> Tensor.c128
```

`nag_real_mat_pow (a, p)` computes the real matrix power `A^p` ([`f01eq`](#val-f01eq)).

### <a name="val-f01fq"></a>`f01fq`

```sml
val f01fq : Tensor.c128 * real -> Tensor.c128
```

`f01fq (a, p)` computes the principal real matrix power `A^p` of complex matrix `a`.

**Equivalents** NAG [`f01fq`](#val-f01fq) ([`nag_complex_mat_pow`](#val-nag_complex_mat_pow)); [`Lapack.matrixRealPower`](../../../tensor/sig/LAPACK.md#val-matrixrealpower).

### <a name="val-nag_complex_mat_pow"></a>`nag_complex_mat_pow`

```sml
val nag_complex_mat_pow : Tensor.c128 * real -> Tensor.c128
```

`nag_complex_mat_pow (a, p)` computes the complex matrix power `A^p` ([`f01fq`](#val-f01fq)).

### <a name="val-f01ef"></a>`f01ef`

```sml
val f01ef : {f : TensorDtype.complex128 -> TensorDtype.complex128,
             deriv : (int * TensorDtype.complex128 -> TensorDtype.complex128) option} -> Tensor.f64 -> Tensor.c128
```

`f01ef spec a` evaluates general analytic matrix function `f(A)` on real `a` via Schur-Parlett.

**Equivalents** NAG [`f01ef`](#val-f01ef) ([`nag_real_mat_fun`](#val-nag_real_mat_fun)); [`Lapack.funmReal`](../../../tensor/sig/LAPACK.md#val-funmreal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01ef.f"></a>`f` | `TensorDtype.complex128 -> TensorDtype.complex128` |  |
| <a name="fld-f01ef.deriv"></a>`deriv` | `(int * TensorDtype.complex128 -> TensorDtype.complex128) option` |  |

### <a name="val-nag_real_mat_fun"></a>`nag_real_mat_fun`

```sml
val nag_real_mat_fun : {f : TensorDtype.complex128 -> TensorDtype.complex128,
                        deriv : (int * TensorDtype.complex128 -> TensorDtype.complex128) option} -> Tensor.f64 -> Tensor.c128
```

`nag_real_mat_fun spec a` evaluates general matrix function `f(A)` on real `a` ([`f01ef`](#val-f01ef)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_mat_fun.f"></a>`f` | `TensorDtype.complex128 -> TensorDtype.complex128` |  |
| <a name="fld-nag_real_mat_fun.deriv"></a>`deriv` | `(int * TensorDtype.complex128 -> TensorDtype.complex128) option` |  |

### <a name="val-f01ff"></a>`f01ff`

```sml
val f01ff : {f : TensorDtype.complex128 -> TensorDtype.complex128,
             deriv : (int * TensorDtype.complex128 -> TensorDtype.complex128) option} -> Tensor.c128 -> Tensor.c128
```

`f01ff spec a` evaluates general analytic matrix function `f(A)` on complex `a` via Schur-Parlett.

**Equivalents** NAG [`f01ff`](#val-f01ff) ([`nag_complex_mat_fun`](#val-nag_complex_mat_fun)); [`Lapack.funm`](../../../tensor/sig/LAPACK.md#val-funm).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01ff.f"></a>`f` | `TensorDtype.complex128 -> TensorDtype.complex128` |  |
| <a name="fld-f01ff.deriv"></a>`deriv` | `(int * TensorDtype.complex128 -> TensorDtype.complex128) option` |  |

### <a name="val-nag_complex_mat_fun"></a>`nag_complex_mat_fun`

```sml
val nag_complex_mat_fun : {f : TensorDtype.complex128 -> TensorDtype.complex128,
                           deriv : (int * TensorDtype.complex128 -> TensorDtype.complex128) option} -> Tensor.c128 -> Tensor.c128
```

`nag_complex_mat_fun spec a` evaluates general matrix function `f(A)` on complex `a` ([`f01ff`](#val-f01ff)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_complex_mat_fun.f"></a>`f` | `TensorDtype.complex128 -> TensorDtype.complex128` |  |
| <a name="fld-nag_complex_mat_fun.deriv"></a>`deriv` | `(int * TensorDtype.complex128 -> TensorDtype.complex128) option` |  |

## Frechet derivatives &amp; condition numbers

### <a name="val-f01gb"></a>`f01gb`

```sml
val f01gb : Tensor.f64 * Tensor.f64 -> {value : Tensor.f64, frechet : Tensor.f64}
```

`f01gb (a, e)` computes real `expm(A)` and its Frechet derivative `L_exp(A, E)`.

**Equivalents** NAG [`f01gb`](#val-f01gb) ([`nag_real_mat_exp_frechet`](#val-nag_real_mat_exp_frechet)); [`Lapack.expmFrechet`](../../../tensor/sig/LAPACK.md#val-expmfrechet).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01gb.value"></a>`value` | `Tensor.f64` |  |
| <a name="fld-f01gb.frechet"></a>`frechet` | `Tensor.f64` |  |

### <a name="val-nag_real_mat_exp_frechet"></a>`nag_real_mat_exp_frechet`

```sml
val nag_real_mat_exp_frechet : Tensor.f64 * Tensor.f64 -> {value : Tensor.f64, frechet : Tensor.f64}
```

`nag_real_mat_exp_frechet (a, e)` computes real `expm` and Frechet derivative ([`f01gb`](#val-f01gb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_mat_exp_frechet.value"></a>`value` | `Tensor.f64` |  |
| <a name="fld-nag_real_mat_exp_frechet.frechet"></a>`frechet` | `Tensor.f64` |  |

### <a name="val-f01hb"></a>`f01hb`

```sml
val f01hb : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`f01hb (a, e)` computes complex `expm(A)` and its Frechet derivative `L_exp(A, E)`.

**Equivalents** NAG [`f01hb`](#val-f01hb) ([`nag_complex_mat_exp_frechet`](#val-nag_complex_mat_exp_frechet)); [`Lapack.expmFrechetComplex`](../../../tensor/sig/LAPACK.md#val-expmfrechetcomplex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01hb.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-f01hb.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-nag_complex_mat_exp_frechet"></a>`nag_complex_mat_exp_frechet`

```sml
val nag_complex_mat_exp_frechet : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`nag_complex_mat_exp_frechet (a, e)` computes complex `expm` and Frechet derivative ([`f01hb`](#val-f01hb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_complex_mat_exp_frechet.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-nag_complex_mat_exp_frechet.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-f01jd"></a>`f01jd`

```sml
val f01jd : Tensor.f64 * Tensor.f64 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`f01jd (a, e)` computes real `logm(A)` and its Frechet derivative `L_log(A, E)`.

**Equivalents** NAG [`f01jd`](#val-f01jd) ([`nag_real_mat_log_frechet`](#val-nag_real_mat_log_frechet)); [`Lapack.logmFrechetReal`](../../../tensor/sig/LAPACK.md#val-logmfrechetreal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01jd.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-f01jd.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-nag_real_mat_log_frechet"></a>`nag_real_mat_log_frechet`

```sml
val nag_real_mat_log_frechet : Tensor.f64 * Tensor.f64 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`nag_real_mat_log_frechet (a, e)` computes real `logm` and Frechet derivative ([`f01jd`](#val-f01jd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_mat_log_frechet.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-nag_real_mat_log_frechet.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-f01kd"></a>`f01kd`

```sml
val f01kd : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`f01kd (a, e)` computes complex `logm(A)` and its Frechet derivative `L_log(A, E)`.

**Equivalents** NAG [`f01kd`](#val-f01kd) ([`nag_complex_mat_log_frechet`](#val-nag_complex_mat_log_frechet)); [`Lapack.logmFrechet`](../../../tensor/sig/LAPACK.md#val-logmfrechet).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01kd.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-f01kd.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-nag_complex_mat_log_frechet"></a>`nag_complex_mat_log_frechet`

```sml
val nag_complex_mat_log_frechet : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`nag_complex_mat_log_frechet (a, e)` computes complex `logm` and Frechet derivative ([`f01kd`](#val-f01kd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_complex_mat_log_frechet.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-nag_complex_mat_log_frechet.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-f01jf"></a>`f01jf`

```sml
val f01jf : Tensor.f64 * Tensor.f64 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`f01jf (a, e)` computes real `sqrtm(A)` and its Frechet derivative `L_sqrt(A, E)`.

**Equivalents** NAG [`f01jf`](#val-f01jf) ([`nag_real_mat_sqrt_frechet`](#val-nag_real_mat_sqrt_frechet)); [`Lapack.sqrtmFrechetReal`](../../../tensor/sig/LAPACK.md#val-sqrtmfrechetreal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01jf.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-f01jf.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-nag_real_mat_sqrt_frechet"></a>`nag_real_mat_sqrt_frechet`

```sml
val nag_real_mat_sqrt_frechet : Tensor.f64 * Tensor.f64 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`nag_real_mat_sqrt_frechet (a, e)` computes real `sqrtm` and Frechet derivative ([`f01jf`](#val-f01jf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_mat_sqrt_frechet.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-nag_real_mat_sqrt_frechet.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-f01kf"></a>`f01kf`

```sml
val f01kf : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`f01kf (a, e)` computes complex `sqrtm(A)` and its Frechet derivative `L_sqrt(A, E)`.

**Equivalents** NAG [`f01kf`](#val-f01kf) ([`nag_complex_mat_sqrt_frechet`](#val-nag_complex_mat_sqrt_frechet)); [`Lapack.sqrtmFrechet`](../../../tensor/sig/LAPACK.md#val-sqrtmfrechet).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01kf.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-f01kf.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-nag_complex_mat_sqrt_frechet"></a>`nag_complex_mat_sqrt_frechet`

```sml
val nag_complex_mat_sqrt_frechet : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}
```

`nag_complex_mat_sqrt_frechet (a, e)` computes complex `sqrtm` and Frechet derivative ([`f01kf`](#val-f01kf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_complex_mat_sqrt_frechet.value"></a>`value` | `Tensor.c128` |  |
| <a name="fld-nag_complex_mat_sqrt_frechet.frechet"></a>`frechet` | `Tensor.c128` |  |

### <a name="val-f01ga"></a>`f01ga`

```sml
val f01ga : Tensor.f64 -> real
```

`f01ga a` estimates the 1-norm condition number of `expm(A)`.

**Equivalents** NAG [`f01ga`](#val-f01ga) ([`nag_real_mat_exp_cond`](#val-nag_real_mat_exp_cond)); [`Lapack.expmCond`](../../../tensor/sig/LAPACK.md#val-expmcond).

### <a name="val-nag_real_mat_exp_cond"></a>`nag_real_mat_exp_cond`

```sml
val nag_real_mat_exp_cond : Tensor.f64 -> real
```

`nag_real_mat_exp_cond a` estimates the 1-norm condition number of `expm(A)` ([`f01ga`](#val-f01ga)).

### <a name="val-f01jc"></a>`f01jc`

```sml
val f01jc : Tensor.c128 -> real
```

`f01jc a` estimates the 1-norm condition number of `logm(A)`.

**Equivalents** NAG [`f01jc`](#val-f01jc) ([`nag_complex_mat_log_cond`](#val-nag_complex_mat_log_cond)); [`Lapack.logmCond`](../../../tensor/sig/LAPACK.md#val-logmcond).

### <a name="val-nag_complex_mat_log_cond"></a>`nag_complex_mat_log_cond`

```sml
val nag_complex_mat_log_cond : Tensor.c128 -> real
```

`nag_complex_mat_log_cond a` estimates the 1-norm condition number of `logm(A)` ([`f01jc`](#val-f01jc)).

### <a name="val-f01je"></a>`f01je`

```sml
val f01je : Tensor.c128 -> real
```

`f01je a` estimates the 1-norm condition number of `sqrtm(A)`.

**Equivalents** NAG [`f01je`](#val-f01je) ([`nag_complex_mat_sqrt_cond`](#val-nag_complex_mat_sqrt_cond)); [`Lapack.sqrtmCond`](../../../tensor/sig/LAPACK.md#val-sqrtmcond).

### <a name="val-nag_complex_mat_sqrt_cond"></a>`nag_complex_mat_sqrt_cond`

```sml
val nag_complex_mat_sqrt_cond : Tensor.c128 -> real
```

`nag_complex_mat_sqrt_cond a` estimates the 1-norm condition number of `sqrtm(A)` ([`f01je`](#val-f01je)).

## Polar, Sylvester, Lyapunov &amp; Riccati equations

### <a name="val-f01fa"></a>`f01fa`

```sml
val f01fa : {side : side} -> 'a Tensor.t -> {u : 'a Tensor.t, p : 'a Tensor.t}
```

`f01fa {side} a` computes the polar decomposition of `a`.

**Equivalents** [`Lapack.polar`](../../../tensor/sig/LAPACK.md#val-polar).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01fa.side"></a>`side` | `side` |  |

### <a name="val-nag_polar"></a>`nag_polar`

```sml
val nag_polar : {side : side} -> 'a Tensor.t -> {u : 'a Tensor.t, p : 'a Tensor.t}
```

`nag_polar {side} a` computes the polar decomposition of `a` ([`f01fa`](#val-f01fa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_polar.side"></a>`side` | `side` |  |

### <a name="val-f01fb"></a>`f01fb`

```sml
val f01fb : 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`f01fb (a, b, c)` solves Sylvester equation `A X + X B = C`.

**Equivalents** [`Lapack.sylvester`](../../../tensor/sig/LAPACK.md#val-sylvester).

### <a name="val-nag_sylvester"></a>`nag_sylvester`

```sml
val nag_sylvester : 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_sylvester (a, b, c)` solves Sylvester equation `A X + X B = C` ([`f01fb`](#val-f01fb)).

### <a name="val-f01ag"></a>`f01ag`

```sml
val f01ag : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`f01ag (a, q)` solves continuous Lyapunov equation `A X + X A^H = Q`.

**Equivalents** [`Lapack.lyapunovContinuous`](../../../tensor/sig/LAPACK.md#val-lyapunovcontinuous).

### <a name="val-nag_lyapunov_continuous"></a>`nag_lyapunov_continuous`

```sml
val nag_lyapunov_continuous : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_lyapunov_continuous (a, q)` solves continuous Lyapunov equation ([`f01ag`](#val-f01ag)).

### <a name="val-f01ah"></a>`f01ah`

```sml
val f01ah : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`f01ah (a, q)` solves discrete Lyapunov equation `A X A^H - X + Q = 0`.

**Equivalents** [`Lapack.lyapunovDiscrete`](../../../tensor/sig/LAPACK.md#val-lyapunovdiscrete).

### <a name="val-nag_lyapunov_discrete"></a>`nag_lyapunov_discrete`

```sml
val nag_lyapunov_discrete : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`nag_lyapunov_discrete (a, q)` solves discrete Lyapunov equation ([`f01ah`](#val-f01ah)).

### <a name="val-f01ab"></a>`f01ab`

```sml
val f01ab : {a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, s : Tensor.f64 option} -> Tensor.f64
```

`f01ab args` solves the continuous-time algebraic Riccati equation (CARE).

**Equivalents** [`Lapack.care`](../../../tensor/sig/LAPACK.md#val-care).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01ab.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-f01ab.b"></a>`b` | `Tensor.f64` |  |
| <a name="fld-f01ab.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-f01ab.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-f01ab.s"></a>`s` | `Tensor.f64 option` |  |

### <a name="val-nag_care"></a>`nag_care`

```sml
val nag_care : {a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, s : Tensor.f64 option} -> Tensor.f64
```

`nag_care args` solves the continuous-time algebraic Riccati equation ([`f01ab`](#val-f01ab)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_care.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-nag_care.b"></a>`b` | `Tensor.f64` |  |
| <a name="fld-nag_care.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-nag_care.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-nag_care.s"></a>`s` | `Tensor.f64 option` |  |

### <a name="val-f01ac"></a>`f01ac`

```sml
val f01ac : {a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, s : Tensor.f64 option} -> Tensor.f64
```

`f01ac args` solves the discrete-time algebraic Riccati equation (DARE).

**Equivalents** [`Lapack.dare`](../../../tensor/sig/LAPACK.md#val-dare).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01ac.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-f01ac.b"></a>`b` | `Tensor.f64` |  |
| <a name="fld-f01ac.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-f01ac.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-f01ac.s"></a>`s` | `Tensor.f64 option` |  |

### <a name="val-nag_dare"></a>`nag_dare`

```sml
val nag_dare : {a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, s : Tensor.f64 option} -> Tensor.f64
```

`nag_dare args` solves the discrete-time algebraic Riccati equation ([`f01ac`](#val-f01ac)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dare.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-nag_dare.b"></a>`b` | `Tensor.f64` |  |
| <a name="fld-nag_dare.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-nag_dare.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-nag_dare.s"></a>`s` | `Tensor.f64 option` |  |

## Storage format conversions

### <a name="val-f01za"></a>`f01za`

```sml
val f01za : {uplo : uplo} -> 'a Tensor.t -> 'a packed
```

`f01za {uplo} a` packs triangle `uplo` of `a` into 1-D packed storage.

**Equivalents** [`Lapack.fullToPacked`](../../../tensor/sig/LAPACK.md#val-fulltopacked).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01za.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_full_to_packed"></a>`nag_full_to_packed`

```sml
val nag_full_to_packed : {uplo : uplo} -> 'a Tensor.t -> 'a packed
```

`nag_full_to_packed {uplo} a` packs triangle `uplo` of `a` ([`f01za`](#val-f01za)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_full_to_packed.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-f01zb"></a>`f01zb`

```sml
val f01zb : {kind : pack_kind} -> 'a packed -> 'a Tensor.t
```

`f01zb {kind} ap` expands packed matrix `ap` into full square storage.

**Equivalents** [`Lapack.packedToFull`](../../../tensor/sig/LAPACK.md#val-packedtofull).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01zb.kind"></a>`kind` | `pack_kind` |  |

### <a name="val-nag_packed_to_full"></a>`nag_packed_to_full`

```sml
val nag_packed_to_full : {kind : pack_kind} -> 'a packed -> 'a Tensor.t
```

`nag_packed_to_full {kind} ap` expands packed matrix `ap` ([`f01zb`](#val-f01zb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_packed_to_full.kind"></a>`kind` | `pack_kind` |  |

### <a name="val-f01zc"></a>`f01zc`

```sml
val f01zc : {kl : int, ku : int} -> 'a Tensor.t -> 'a banded
```

`f01zc {kl, ku} a` extracts general banded matrix from full 2-D `a`.

**Equivalents** [`Lapack.fullToBanded`](../../../tensor/sig/LAPACK.md#val-fulltobanded).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01zc.kl"></a>`kl` | `int` |  |
| <a name="fld-f01zc.ku"></a>`ku` | `int` |  |

### <a name="val-nag_full_to_banded"></a>`nag_full_to_banded`

```sml
val nag_full_to_banded : {kl : int, ku : int} -> 'a Tensor.t -> 'a banded
```

`nag_full_to_banded {kl, ku} a` extracts banded matrix ([`f01zc`](#val-f01zc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_full_to_banded.kl"></a>`kl` | `int` |  |
| <a name="fld-nag_full_to_banded.ku"></a>`ku` | `int` |  |

### <a name="val-f01zd"></a>`f01zd`

```sml
val f01zd : 'a banded -> 'a Tensor.t
```

`f01zd ab` expands general banded matrix `ab` into full 2-D storage.

**Equivalents** [`Lapack.bandedToFull`](../../../tensor/sig/LAPACK.md#val-bandedtofull).

### <a name="val-nag_banded_to_full"></a>`nag_banded_to_full`

```sml
val nag_banded_to_full : 'a banded -> 'a Tensor.t
```

`nag_banded_to_full ab` expands banded matrix `ab` ([`f01zd`](#val-f01zd)).

### <a name="val-f01ze"></a>`f01ze`

```sml
val f01ze : {transr : trans, uplo : uplo} -> 'a Tensor.t -> 'a rfp
```

`f01ze {transr, uplo} a` converts triangle `uplo` of `a` into RFP format.

**Equivalents** [`Lapack.fullToRfp`](../../../tensor/sig/LAPACK.md#val-fulltorfp).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01ze.transr"></a>`transr` | `trans` |  |
| <a name="fld-f01ze.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_full_to_rfp"></a>`nag_full_to_rfp`

```sml
val nag_full_to_rfp : {transr : trans, uplo : uplo} -> 'a Tensor.t -> 'a rfp
```

`nag_full_to_rfp {transr, uplo} a` converts `a` into RFP format ([`f01ze`](#val-f01ze)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_full_to_rfp.transr"></a>`transr` | `trans` |  |
| <a name="fld-nag_full_to_rfp.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-f01zf"></a>`f01zf`

```sml
val f01zf : {kind : pack_kind} -> 'a rfp -> 'a Tensor.t
```

`f01zf {kind} rf` expands RFP matrix `rf` into full square storage.

**Equivalents** [`Lapack.rfpToFull`](../../../tensor/sig/LAPACK.md#val-rfptofull).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f01zf.kind"></a>`kind` | `pack_kind` |  |

### <a name="val-nag_rfp_to_full"></a>`nag_rfp_to_full`

```sml
val nag_rfp_to_full : {kind : pack_kind} -> 'a rfp -> 'a Tensor.t
```

`nag_rfp_to_full {kind} rf` expands RFP matrix `rf` ([`f01zf`](#val-f01zf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_rfp_to_full.kind"></a>`kind` | `pack_kind` |  |

---

<sub>Generated by runedoc from lib/compat/nag/linalg/nag\_f01\_sig.sml; do not edit.</sub>
